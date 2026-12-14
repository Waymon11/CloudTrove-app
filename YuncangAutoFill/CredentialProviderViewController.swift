// CredentialProviderViewController.swift —— 凭据提供程序扩展
// 用户点键盘密码建议后，系统回调本控制器；从 App Group 共享容器读取已解密密码返回。
// 采用「主 App 解锁后免密填充」：扩展不解密、不联网，只读共享容器，无需 Face ID / 主密码。
import UIKit
import AuthenticationServices

final class CredentialProviderViewController: ASCredentialProviderViewController {

    private var candidates: [Credential] = []
    private var tableView: UITableView!
    private var pendingIdentity: ASPasswordCredentialIdentity?

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        // cell 在 cellForRowAt 里用 .subtitle 样式重建（见下）
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))
    }

    // 用户点输入框、展开"密码"列表时调用
    // 正确签名（iOS 12+）：prepareCredentialList(for:) 无 completion 参数；
    // 候选身份已由主 App 通过 ASCredentialIdentityStore 注册，这里只准备自定义列表数据源。
    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        let requestedHosts = Set(serviceIdentifiers.map { $0.identifier.lowercased() })
        let all = SharedStore.loadCredentials()
        candidates = requestedHosts.isEmpty ? all : all.filter { requestedHosts.contains($0.host) }
        tableView.reloadData()
    }

    // 建议栏直接点选（免交互）
    override func provideCredentialWithoutUserInteraction(for credentialIdentity: ASPasswordCredentialIdentity) {
        guard let cred = locate(credentialIdentity) else {
            cancel(with: ASExtensionError.credentialIdentityNotFound)
            return
        }
        complete(with: cred)
    }

    // 需要展示自定义选择界面（多账号 / 用户主动要求）
    // 正确签名（iOS 12+，iOS 17 deprecated）：无 completion 参数。
    override func prepareInterfaceToProvideCredential(for credentialIdentity: ASPasswordCredentialIdentity) {
        pendingIdentity = credentialIdentity
        candidates = SharedStore.loadCredentials()
        tableView.reloadData()
    }

    // 用户从扩展图标主动打开时
    override func prepareInterfaceForExtensionConfiguration() {
        candidates = SharedStore.loadCredentials()
        tableView.reloadData()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let identity = pendingIdentity {
            if let cred = locate(identity) { complete(with: cred) }
            pendingIdentity = nil
        }
    }

    @objc private func cancelTapped() { cancel(with: ASExtensionError.userCanceled) }

    // MARK: - helpers

    private func identity(of cred: Credential) -> ASPasswordCredentialIdentity {
        ASPasswordCredentialIdentity(
            serviceIdentifier: ASCredentialServiceIdentifier(identifier: cred.host, type: .domain),
            user: cred.username.isEmpty ? cred.label : cred.username,
            recordIdentifier: CredentialIdentityRegistrar.recordID(host: cred.host, username: cred.username)
        )
    }

    private func locate(_ identity: ASPasswordCredentialIdentity) -> Credential? {
        let rid = identity.recordIdentifier ?? ""
        return SharedStore.loadCredentials().first {
            CredentialIdentityRegistrar.recordID(host: $0.host, username: $0.username) == rid
        }
    }

    private func complete(with cred: Credential) {
        let pc = ASPasswordCredential(user: cred.username, password: cred.password)
        extensionContext.completeRequest(withSelectedCredential: pc, completionHandler: nil)
    }

    private func cancel(with code: ASExtensionError.Code) {
        extensionContext.cancelRequest(withError: NSError(domain: ASExtensionErrorDomain, code: code.rawValue, userInfo: nil))
    }
}

extension CredentialProviderViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tv: UITableView, numberOfRowsInSection section: Int) -> Int { candidates.count }
    func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "cell")
        let c = candidates[ip.row]
        cell.textLabel?.text = c.label.isEmpty ? c.host : c.label
        cell.detailTextLabel?.text = c.username.isEmpty ? c.host : c.username
        return cell
    }
    func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) { complete(with: candidates[ip.row]) }
}
