import Foundation
import SwiftUI

/// 管理后台登录：图形验证码 + SM2 加密口令（与小程序 token 无关）。
@MainActor
struct AdminLoginView: View {
    @EnvironmentObject private var session: AdminSession
    @Environment(\.dismiss) private var dismiss

    @State private var account = ""
    @State private var password = ""
    @State private var code = ""
    @State private var captcha: AdminCaptcha?
    @State private var captchaImage: UIImage?
    @State private var loadingCaptcha = false
    @State private var submitting = false
    @State private var rememberPassword = true
    @State private var manualToken = ""
    @State private var showManual = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("账号") {
                        TextField("管理员账号", text: $account)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                    }
                    HStack(spacing: 8) {
                        Label("密码", systemImage: "lock")
                        Spacer(minLength: 8)
                        SecureField("登录密码", text: $password)
                            .multilineTextAlignment(.trailing)
                            .textContentType(.password)
                    }
                    Toggle("记住密码", isOn: $rememberPassword)
                        .tint(.indigo)
                } header: {
                    Text("管理员账号")
                }

                Section {
                    HStack(spacing: 10) {
                        Button {
                            Task { await loadCaptcha() }
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(UIColor.secondarySystemFill))
                                if let captchaImage {
                                    Image(uiImage: captchaImage)
                                        .resizable()
                                        .scaledToFit()
                                        .padding(4)
                                } else if loadingCaptcha {
                                    ProgressView().scaleEffect(0.8)
                                } else {
                                    Text("获取验证码")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 108, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(loadingCaptcha || submitting)
                        .accessibilityLabel("刷新验证码")

                        TextField("4 位验证码", text: $code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("验证码")
                } footer: {
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if submitting {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "person.badge.key.fill")
                            }
                            Text(submitting ? "登录中…" : "登录管理后台")
                            Spacer()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(submitting || account.isEmpty || password.isEmpty || code.isEmpty)
                }

                Section {
                    if showManual {
                        TextField("粘贴后台 token", text: $manualToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.footnote, design: .monospaced))
                        Button("使用该 token") {
                            Task {
                                submitting = true
                                let ok = await session.useManualToken(manualToken)
                                submitting = false
                                if ok { dismiss() }
                            }
                        }
                        .disabled(submitting || manualToken.isEmpty)
                    } else {
                        Button("直接使用已有 token") {
                            showManual = true
                        }
                    }
                }

                if session.hasToken {
                    Section {
                        Button("退出当前后台账号", role: .destructive) {
                            session.signOut()
                            dismiss()
                        }
                    } footer: {
                        Text("当前：\(session.displayName)")
                    }
                }
            }
            .navigationTitle("管理后台登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .task {
                if account.isEmpty { account = session.account }
                if password.isEmpty { password = session.savedPassword ?? "" }
                if captcha == nil { await loadCaptcha() }
            }
        }
    }

    private func loadCaptcha() async {
        loadingCaptcha = true
        errorMessage = nil
        do {
            let value = try await AdminAPI.shared.captcha()
            captcha = value
            captchaImage = Self.decode(value.imageBase64)
            code = ""
            loadingCaptcha = false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "验证码获取失败"
            loadingCaptcha = false
        } catch {
            errorMessage = error.localizedDescription
            loadingCaptcha = false
        }
    }

    private func submit() async {
        guard let captcha else {
            errorMessage = "请先获取验证码"
            return
        }
        guard code.count == 4 else {
            errorMessage = "验证码为 4 位数字"
            return
        }
        submitting = true
        errorMessage = nil
        let rawPassword = password
        do {
            let cipher = try await Task.detached(priority: .userInitiated) {
                try SM2Crypto.encrypt(rawPassword)
            }.value
            _ = try await session.login(
                account: account,
                passwordCipherHex: cipher,
                validCode: code,
                reqNo: captcha.reqNo,
                rawPassword: rawPassword,
                rememberPassword: rememberPassword
            )
            submitting = false
            dismiss()
        } catch let error as SM2Error {
            submitting = false
            errorMessage = "SM2 加密失败：\(error.localizedDescription)"
        } catch let error as APIError {
            submitting = false
            errorMessage = error.errorDescription ?? "登录失败"
            await loadCaptcha()
        } catch {
            submitting = false
            errorMessage = error.localizedDescription
            await loadCaptcha()
        }
    }

    private static func decode(_ base64: String) -> UIImage? {
        var text = base64
        if let range = text.range(of: "base64,") {
            text = String(text[range.upperBound...])
        }
        guard let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters) else {
            return nil
        }
        return UIImage(data: data)
    }
}