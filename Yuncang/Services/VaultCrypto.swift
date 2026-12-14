// VaultCrypto.swift —— 云藏零知识加密的 Swift 实现
// 必须与 web/js/crypto.js 逐字节同构：
//   masterKey = Argon2id(NFKD(password), salt, m=65536KiB,t=3,p=4) [32B]
//   authKey   = HKDF-SHA256(masterKey, salt, "pv-auth-v1")          [32B]
//   authHash  = SHA256(authKey)  -> 登录凭证
//   wrapKey   = HKDF-SHA256(masterKey, salt, "pv-wrap-v1")          [32B]
//   accountKey= AES-GCM(wrapKey, unwrapped, aad="pv:accountkey")
//   vaultKey  = AES-GCM(accountKey, unwrapped, aad="pv:vaultkey:"+vaultId)
//   item      = AES-GCM(vaultKey, json, aad="pv:item:"+vaultId+":"+itemId)
// 密文布局：12B nonce || ciphertext || 16B tag，整体 base64（与 noble / WebCrypto 一致）

import Foundation
import CryptoKit
import Argon2

enum VaultCryptoError: Error {
    case badCiphertext
    case badPassword
    case badBase64
    case invalidKey
}

struct Session {
    let accountKey: SymmetricKey
    let vaultKeys: [String: SymmetricKey] // vaultId -> key
}

struct VaultCrypto {

    // MARK: - 基础工具

    static func b64d(_ s: String) throws -> Data {
        guard let d = Data(base64Encoded: s) else { throw VaultCryptoError.badBase64 }
        return d
    }

    static func b64e(_ d: Data) -> String { d.base64EncodedString() }

    // noble 侧对密码做 NFKD 归一化后取 UTF-8。Swift 的 decomposedStringWithCompatibilityMapping 即 NFKD。
    static func normalizePassword(_ s: String) -> Data {
        Data(s.decomposedStringWithCompatibilityMapping.utf8)
    }

    // MARK: - KDF 与派生

    // Argon2id，参数与 noble 一致（v=1.3 / RFC 9106）。dugleelabs/swift-argon2 输出与 C 参考实现字节一致。
    static func deriveMasterKey(password: String, salt: Data) throws -> Data {
        try Argon2.hash(
            password: normalizePassword(password),
            salt: salt,
            iterations: 3,
            memory: 65536,   // KiB = 64 MiB
            parallelism: 4,
            outputLength: 32,
            variant: .id
        )
    }

    static func hkdfSHA256(key: Data, salt: Data, info: String) -> SymmetricKey {
        SymmetricKey(data: HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: key),
            salt: salt,
            info: Data(info.utf8),
            outputByteCount: 32
        ))
    }

    static func deriveSubkeys(masterKey: Data, salt: Data) -> (authKey: SymmetricKey, wrapKey: SymmetricKey) {
        let authKey = hkdfSHA256(key: masterKey, salt: salt, info: "pv-auth-v1")
        let wrapKey = hkdfSHA256(key: masterKey, salt: salt, info: "pv-wrap-v1")
        return (authKey, wrapKey)
    }

    static func authHash(authKey: SymmetricKey) -> String {
        let digest = SHA256.hash(data: authKey.withUnsafeBytes { Data($0) })
        return b64e(Data(digest))
    }

    // MARK: - AES-256-GCM

    // 解密 noble 布局：12B nonce || ct+tag。CryptoKit 的 combined 正是该布局。
    static func aesDecrypt(key: SymmetricKey, blob: Data, aad: String) throws -> Data {
        guard blob.count >= 28 else { throw VaultCryptoError.badCiphertext }
        let nonceData = blob.subdata(in: 0..<12)
        let rest = blob.subdata(in: 12..<blob.count)
        let ct = rest.subdata(in: 0..<(rest.count - 16))
        let tag = rest.suffix(16)
        let box = try AES.GCM.SealedBox(
            nonce: AES.GCM.Nonce(data: nonceData),
            ciphertext: ct,
            tag: tag
        )
        return try AES.GCM.open(box, using: key, authenticating: Data(aad.utf8))
    }

    // MARK: - 解锁

    // 与 web/js/crypto.js unlock() 完全对应
    static func unlock(
        email: String,
        password: String,
        kdfSaltB64: String,
        wrappedAccountKeyB64: String,
        vaults: [(id: String, wrappedVaultKey: String)]
    ) throws -> Session {
        let salt = try b64d(kdfSaltB64)
        let masterKey = try deriveMasterKey(password: password, salt: salt)
        let sub = deriveSubkeys(masterKey: masterKey, salt: salt)
        let wak = try b64d(wrappedAccountKeyB64)
        let accountKeyData: Data
        do {
            accountKeyData = try aesDecrypt(key: sub.wrapKey, blob: wak, aad: "pv:accountkey")
        } catch {
            throw VaultCryptoError.badPassword
        }
        let accountKey = SymmetricKey(data: accountKeyData)
        var vaultKeys: [String: SymmetricKey] = [:]
        for v in vaults {
            let wk = try b64d(v.wrappedVaultKey)
            let plain = try aesDecrypt(key: accountKey, blob: wk, aad: "pv:vaultkey:" + v.id)
            vaultKeys[v.id] = SymmetricKey(data: plain)
        }
        return Session(accountKey: accountKey, vaultKeys: vaultKeys)
    }

    // MARK: - 条目解密

    struct LoginEntry {
        let itemId: String
        let name: String
        let url: String
        let username: String
        let password: String
    }

    static func decryptLoginItem(
        session: Session,
        vaultId: String,
        itemId: String,
        contentEncB64: String
    ) throws -> LoginEntry? {
        guard let vk = session.vaultKeys[vaultId] else { return nil }
        let blob = try b64d(contentEncB64)
        let plain = try aesDecrypt(key: vk, blob: blob, aad: "pv:item:" + vaultId + ":" + itemId)
        guard let obj = try JSONSerialization.jsonObject(with: plain) as? [String: Any] else { return nil }
        let itemType = obj["itemType"] as? String ?? "login"
        if itemType != "login" { return nil }
        return LoginEntry(
            itemId: itemId,
            name: obj["name"] as? String ?? "",
            url: obj["url"] as? String ?? "",
            username: obj["username"] as? String ?? "",
            password: obj["password"] as? String ?? ""
        )
    }
}
