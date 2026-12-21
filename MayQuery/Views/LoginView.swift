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
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    formCard
                }
                .padding(14)
            }
            .background(LiquidGlassBackground())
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

    private var headerCard: some View {
        CardView {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.mayPrimary, Color(red: 0.35, green: 0.75, blue: 1.0)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 52, height: 52)
                    Image(systemName: "person.badge.key.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("智慧五月花账号登录")
                        .font(.headline)
                    Text("密码在本地用 SM2 公钥加密后发送到登录接口，成功即获取 token 并自动保存到账号管理。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var formCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                fieldLabel("账号")
                inputField(icon: "person.fill") {
                    TextField("学号 / 工号 / 登录账号", text: $account)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                        .font(.subheadline)
                }

                fieldLabel("密码")
                inputField(icon: "lock.fill") {
                    if showPassword {
                        TextField("登录密码", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.password)
                            .font(.subheadline)
                    } else {
                        SecureField("登录密码", text: $password)
                            .textContentType(.password)
                            .font(.subheadline)
                    }
                    Button {
                        showPassword.toggle()
                    } label: {
                        Image(systemName: showPassword ? "eye.slash" : "eye")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(showPassword ? "隐藏密码" : "显示密码")
                }

                Toggle(isOn: $rememberPassword) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("记住密码").font(.subheadline)
                        Text("存入系统 Keychain，可在账号管理中删除")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(Color.mayPrimary)

                if loading {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.8)
                        Text("正在 SM2 加密密码并登录…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let errorMessage {
                    ErrorBanner(message: errorMessage)
                }

                Button {
                    Task { await performLogin() }
                } label: {
                    HStack(spacing: 6) {
                        if loading {
                            ProgressView().tint(.white).scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        Text(loading ? "登录中…" : "登录并获取 Token")
                    }
                }
                .buttonStyle(GlassPrimaryButtonStyle())
                .disabled(loading || account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)

                Text("登录请求：POST /auth/may/attendance/login，参数 account 与 SM2 加密后的 password（C1C3C2）。登录成功后 token 写入本机账号列表，可在「账号管理」中切换或删除。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, -6)
    }

    private func inputField<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(Color.mayPrimary)
                .frame(width: 18)
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
        )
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
