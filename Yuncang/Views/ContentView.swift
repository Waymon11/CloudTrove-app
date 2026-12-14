// ContentView.swift —— 云藏 iPhone 主界面：解锁并同步密码到自动填充
import SwiftUI

struct ContentView: View {
    @State private var server = SharedStore.serverBaseURL
    @State private var email = SharedStore.email
    @State private var password = ""
    @State private var busy = false
    @State private var status = ""
    @State private var isError = false
    @State private var syncedCount = SharedStore.loadCredentials().count

    var body: some View {
        NavigationStack {
            Form {
                Section("云藏服务器") {
                    TextField("http://192.168.2.112:8088", text: $server)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                }
                Section("账号") {
                    TextField("邮箱", text: $email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                    SecureField("主密码", text: $password)
                }
                Section {
                    Button {
                        Task { await doUnlock() }
                    } label: {
                        HStack {
                            Spacer()
                            if busy { ProgressView() }
                            Text(busy ? "解锁中…" : "解锁并同步到自动填充")
                            Spacer()
                        }
                    }
                    .disabled(busy || email.isEmpty || password.isEmpty || server.isEmpty)
                }
                Section {
                    HStack {
                        Text("已同步密码")
                        Spacer()
                        Text("\(syncedCount) 条").foregroundStyle(.secondary)
                    }
                    if syncedCount > 0 {
                        Button("清除本机已同步密码", role: .destructive) {
                            SharedStore.clearCredentials()
                            CredentialIdentityRegistrar.clear()
                            syncedCount = 0
                            status = "已清除。下次解锁会重新同步。"
                            isError = false
                        }
                    }
                } footer: {
                    Text("解锁后，密码会保存在本机供系统自动填充使用。主密码不会上传，也不会存到本机。")
                }
                if !status.isEmpty {
                    Section {
                        Text(status)
                            .foregroundStyle(isError ? .red : .green)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("云藏")
        }
    }

    private func doUnlock() async {
        busy = true
        status = ""
        defer { busy = false }
        do {
            let r = try await VaultUnlocker.unlockAndSync(email: email, password: password, baseURL: server)
            syncedCount = r.count
            status = r.message
            isError = false
            password = ""
        } catch {
            status = error.localizedDescription
            isError = true
        }
    }
}
