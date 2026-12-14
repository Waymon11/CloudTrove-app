// VaultUnlocker.swift —— 登录解锁并同步凭据到自动填充共享容器
import Foundation

struct UnlockResult {
    let count: Int
    let message: String
}

enum UnlockError: LocalizedError {
    case passwordWrong
    case network(String)
    case parse
    var errorDescription: String? {
        switch self {
        case .passwordWrong: return "主密码错误，或该账号尚未在云藏网页端创建"
        case .network(let s): return "网络错误：" + s
        case .parse: return "服务端返回格式异常"
        }
    }
}

struct VaultUnlocker {
    static func unlockAndSync(email: String, password: String, baseURL: String) async throws -> UnlockResult {
        let api = VaultAPI(base: baseURL)

        // 1) 预登录拿 kdfSalt
        let pre: LoginPreResp
        do { pre = try await api.loginPre(email: email) }
        catch { throw UnlockError.network(error.localizedDescription) }
        guard let salt = Data(base64Encoded: pre.kdfSalt) else { throw UnlockError.parse }

        // 2) 本地派生 authHash（主密码不上传）
        let masterKey: Data
        do { masterKey = try VaultCrypto.deriveMasterKey(password: password, salt: salt) }
        catch { throw UnlockError.network("Argon2 派生失败") }
        let sub = VaultCrypto.deriveSubkeys(masterKey: masterKey, salt: salt)
        let authHash = VaultCrypto.authHash(authKey: sub.authKey)

        // 3) 登录，拿 token / vaults / wrappedAccountKey
        let login: LoginResp
        do { login = try await api.login(email: email, authHash: authHash) }
        catch { throw UnlockError.network(error.localizedDescription) }
        guard let wak = login.wrappedAccountKey, !wak.isEmpty else { throw UnlockError.parse }

        // 4) 解出 accountKey / vaultKeys
        let session: Session
        do {
            let vaults = login.vaults.map { (id: $0.id, wrappedVaultKey: $0.wrappedVaultKey) }
            session = try VaultCrypto.unlock(
                email: email, password: password,
                kdfSaltB64: pre.kdfSalt,
                wrappedAccountKeyB64: wak,
                vaults: vaults
            )
        } catch {
            throw UnlockError.passwordWrong
        }

        // 5) 拉取并解密全部登录条目
        var creds: [Credential] = []
        let now = Int64(Date().timeIntervalSince1970)
        for v in login.vaults {
            let items: [ItemOut]
            do { items = try await api.listItems(vaultId: v.id) }
            catch { continue }
            for it in items where !(it.deleted ?? false) && (it.itemType ?? "login") == "login" {
                guard let entry = try? VaultCrypto.decryptLoginItem(
                    session: session, vaultId: v.id, itemId: it.id, contentEncB64: it.contentEnc
                ) else { continue }
                guard let host = hostOf(entry.url), !host.isEmpty, !entry.password.isEmpty else { continue }
                creds.append(Credential(host: host, username: entry.username, password: entry.password,
                                        label: entry.name, updatedAt: now))
            }
        }

        SharedStore.saveCredentials(creds)
        SharedStore.serverBaseURL = baseURL
        SharedStore.email = email
        CredentialIdentityRegistrar.register(credentials: creds)
        return UnlockResult(count: creds.count, message: "已同步 \(creds.count) 条密码到自动填充")
    }

    // 从 url 提取 hostname（与 web/js/icons.js hostOf 一致）
    static func hostOf(_ url: String) -> String? {
        var s = url
        if !s.contains("://") { s = "https://" + s }
        guard let u = URL(string: s), let h = u.host, h.contains(".") else { return nil }
        return h.lowercased()
    }
}
