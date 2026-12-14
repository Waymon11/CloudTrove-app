// VaultAPI.swift —— 云藏服务端 REST 客户端（纯 URLSession，不依赖网页）
import Foundation

struct VaultInfo: Decodable {
    let id: String
    let wrappedVaultKey: String
    let nameEnc: String?
}

struct ItemOut: Decodable {
    let id: String
    let contentEnc: String
    let itemType: String?
    let deleted: Bool?
}

struct LoginPreResp: Decodable {
    let kdfSalt: String
    let kdfParamsVersion: Int?
}

struct LoginResp: Decodable {
    let token: String
    let vaults: [VaultInfo]
    let kdfSalt: String?
    let wrappedAccountKey: String?
}

enum APIError: Error, LocalizedError {
    case badURL
    case http(Int, String)
    case decode
    var errorDescription: String? {
        switch self {
        case .badURL: return "服务器地址无效"
        case .http(let code, let m): return "服务器错误 \(code): \(m)"
        case .decode: return "响应格式错误"
        }
    }
}

final class VaultAPI {
    let base: String
    private var token: String?

    init(base: String) {
        self.base = base.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func request<T: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil, auth: Bool = true) async throws -> T {
        guard let url = URL(string: base + path) else { throw APIError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let t = token { req.setValue("Bearer " + t, forHTTPHeaderField: "Authorization") }
        if let body = body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, resp) = try await URLSession.shared.dataTask(for: req)
        guard let http = resp as? HTTPURLResponse else { throw APIError.decode }
        guard (200..<300).contains(http.statusCode) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String ?? "请求失败"
            throw APIError.http(http.statusCode, msg)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.decode }
    }

    func status() async throws -> [String: Any] {
        guard let url = URL(string: base + "/v1/status") else { throw APIError.badURL }
        let (data, _) = try await URLSession.shared.data(from: url)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    func loginPre(email: String) async throws -> LoginPreResp {
        try await request("/v1/login/pre", method: "POST", body: ["email": email], auth: false)
    }

    func login(email: String, authHash: String, deviceName: String = "云藏 iPhone") async throws -> LoginResp {
        let r: LoginResp = try await request("/v1/login", method: "POST",
            body: ["email": email, "authHash": authHash, "deviceName": deviceName], auth: false)
        self.token = r.token
        return r
    }

    func listItems(vaultId: String) async throws -> [ItemOut] {
        let q = vaultId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? vaultId
        return try await request("/v1/items?vaultId=\(q)")
    }
}
