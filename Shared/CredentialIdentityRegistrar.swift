// CredentialIdentityRegistrar.swift —— 向系统注册凭据标识（只有域名+用户名，不含密码）
// 系统据此在键盘 QuickType 栏给出密码建议；用户点选后才向扩展索取密码。
import Foundation
import AuthenticationServices

struct CredentialIdentityRegistrar {
    // recordIdentifier 用 host + 用户名，扩展据此在共享容器里定位密码
    static func recordID(host: String, username: String) -> String {
        host + "\u{1F}" + username
    }

    static func register(credentials: [Credential], completion: ((Bool) -> Void)? = nil) {
        let store = ASCredentialIdentityStore.shared
        store.getState { state in
            guard state.isEnabled else { completion?(false); return }
            let identities: [ASPasswordCredentialIdentity] = credentials.compactMap { c in
                let svc = ASCredentialServiceIdentifier(identifier: c.host, type: .domain)
                return ASPasswordCredentialIdentity(
                    serviceIdentifier: svc,
                    user: c.username.isEmpty ? c.label : c.username,
                    recordIdentifier: recordID(host: c.host, username: c.username)
                )
            }
            if #available(iOS 17.0, *) {
                store.replaceCredentialIdentities(with: identities) { result, error in
                    completion?(error == nil)
                }
            } else {
                store.saveCredentialIdentities(identities) { success, error in
                    completion?(success)
                }
            }
        }
    }

    static func clear(completion: ((Bool) -> Void)? = nil) {
        let store = ASCredentialIdentityStore.shared
        store.getState { state in
            guard state.isEnabled else { completion?(false); return }
            if #available(iOS 17.0, *) {
                store.removeAllCredentialIdentities { result, error in completion?(error == nil) }
            } else {
                store.removeAllCredentialIdentities { success, error in completion?(success) }
            }
        }
    }
}
