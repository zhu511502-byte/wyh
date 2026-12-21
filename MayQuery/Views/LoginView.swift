import Foundation
import SwiftUI

@MainActor
struct LoginView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @Environment(\.dismiss) private var dismiss

    let onSuccess: (SavedAccount) -> Void

    @State private var account: String
    @State private var password: String
    @State private var rememberPassword: Bool
    @State private var showPassword = false
    @State private var loading = false
    @State private var errorMessage: String?

    init(
        prefillAccount: String = "",
        prefillPassword: String = "",
        rememberPassword: Bool = true,
        onSuccess: @escaping (SavedAccount) -> Void
    ) {
        self.onSuccess = onSuccess
        _account = State(initialValue: prefillAccount)
        _password = State(initialValue: prefillPassword)
        _rememberPassword = State(initialValue: rememberPassword)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("账号") {
                        TextField("学号 / 工号 / 账号", text: $account)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                    }

                    HStack(spacing: 8) {
                        Label("密码", systemImage: "lock")
                        Spacer(minLength: 8)
                        if showPassword {
                            TextField("登录密码", text: $password)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textContentType(.password)
                        } else {
                            SecureField("登录密码", text: $password)
                                .multilineTextAlignment(.trailing)
                                .textContentType(.password)
                        }
                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(showPassword ? "隐藏密码" : "显示密码")
                    }

                    Toggle(isOn: $rememberPassword) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("记住密码")
                            Text("存入系统 Keychain，可在账号管理中删除")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.indigo)
                } header: {
                    Text("智慧五月花账号")
                } footer: {
                    Text("密码在本地用 SM2 公钥加密后发送到登录接口，成功即获取 token 并自动保存到账号管理。")
                }

                Section {
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在 SM2 加密密码并登录…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(errorMessage)
                                .font(.footnote)
                        }
                    }

                    Button {
                        Task { await performLogin() }
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            if loading {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "arrow.right.circle.fill")
                            }
                            Text(loading ? "登录中…" : "登录并获取 Token")
                            Spacer()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(loading || account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                } footer: {
                    Text("POST /auth/may/attendance/login · account + SM2(password, C1C3C2)")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("登录小程序账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func performLogin() async {
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAccount.isEmpty else {
            errorMessage = "请输入账号"
            return
        }
        guard !password.isEmpty else {
            errorMessage = "请输入密码"
            return
        }
        guard !loading else { return }

        loading = true
        errorMessage = nil
        let rawPassword = password
        let remember = rememberPassword
        do {
            let cipherHex = try await Task.detached(priority: .userInitiated) {
                try SM2Crypto.encrypt(rawPassword)
            }.value
            let result = try await MayAPI.shared.login(account: trimmedAccount, passwordCipherHex: cipherHex)
            let saved = tokenStore.saveLogin(
                account: trimmedAccount,
                password: rawPassword,
                rememberPassword: remember,
                result: result
            )
            loading = false
            AuditLog.shared.addEvent("账号登录成功：\(saved.displayName)（\(saved.maskedAccount)）· \(saved.roleText)")
            onSuccess(saved)
            dismiss()
        } catch let error as SM2Error {
            loading = false
            errorMessage = "SM2 加密失败：\(error.localizedDescription)"
        } catch let error as APIError {
            loading = false
            errorMessage = error.errorDescription ?? "登录失败"
        } catch {
            loading = false
            errorMessage = "登录失败：\(error.localizedDescription)"
        }
    }
}
