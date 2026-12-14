// SharedStore.swift —— 主 App 与凭据扩展通过 App Group 共享已解密凭据
// 敏感数据只存在 App Group 容器（本 App 与扩展专属），不落服务端、不进明文备份云。
import Foundation

struct Credential: Codable, Hashable {
    let host: String        // 精确域名，来自条目 url 的 hostname
    let username: String
    let password: String
    let label: String       // 条目名称/备注，用于扩展里展示
    let updatedAt: Int64
}

enum SharedStore {
    static let groupID = "group.com.waymon.yuncang"
    static let credKey = "autofill.credentials.v1"
    static let serverKey = "server.baseurl"
    static let emailKey = "account.email"

    static func defaults() -> UserDefaults? { UserDefaults(suiteName: groupID) }

    static func saveCredentials(_ creds: [Credential]) {
        guard let d = defaults(), let data = try? JSONEncoder().encode(creds) else { return }
        d.set(data, forKey: credKey)
    }

    static func loadCredentials() -> [Credential] {
        guard let d = defaults(), let data = d.data(forKey: credKey) else { return [] }
        return (try? JSONDecoder().decode([Credential].self, from: data)) ?? []
    }

    static func clearCredentials() { defaults()?.removeObject(forKey: credKey) }

    static var serverBaseURL: String {
        get { defaults()?.string(forKey: serverKey) ?? "http://192.168.2.112:8088" }
        set { defaults()?.set(newValue, forKey: serverKey) }
    }

    static var email: String {
        get { defaults()?.string(forKey: emailKey) ?? "" }
        set { defaults()?.set(newValue, forKey: emailKey) }
    }
}
