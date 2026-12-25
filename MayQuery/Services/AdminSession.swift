import Foundation
import Combine

/// 管理后台登录状态：token 存 Keychain，账号名存 UserDefaults，可选记住密码。
@MainActor
final class AdminSession: ObservableObject {
    static let shared = AdminSession()

    private enum Keys {
        static let token = "admin.token"
        static let account = "admin.account"
        static let password = "admin.password"
    }

    private let defaults = UserDefaults.standard

    @Published private(set) var token: String
    @Published private(set) var user: AdminUser?
    @Published private(set) var account: String
    @Published var validating = false
    @Published var errorMessage: String?

    init() {
        self.account = defaults.string(forKey: Keys.account) ?? ""
        self.token = KeychainStore.password(for: Keys.token) ?? ""
    }

    var hasToken: Bool { !token.isEmpty }
    var isLoggedIn: Bool { hasToken && user != nil }
    var displayName: String {
        if let user, !user.name.isEmpty { return user.name }
        return account.isEmpty ? "管理员" : account
    }

    var savedPassword: String? { KeychainStore.password(for: Keys.password) }

    /// 启动时校验已保存的 token（失效则清理）。
    func restore() async {
        guard !token.isEmpty, !validating else { return }
        validating = true
        do {
            user = try await AdminAPI.shared.me(token: token)
            errorMessage = nil
        } catch let error as APIError {
            if case .unauthorized = error {
                signOut(errorMessage: "后台登录已过期，请重新登录")
            } else {
                errorMessage = error.errorDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        validating = false
    }

    /// 图形验证码 + SM2 口令登录。
    @discardableResult
    func login(
        account rawAccount: String,
        passwordCipherHex: String,
        validCode: String,
        reqNo: String,
        rawPassword: String?,
        rememberPassword: Bool
    ) async throws -> AdminUser {
        let trimmed = rawAccount.trimmingCharacters(in: .whitespacesAndNewlines)
        let newToken = try await AdminAPI.shared.login(
            account: trimmed,
            passwordCipherHex: passwordCipherHex,
            validCode: validCode,
            reqNo: reqNo
        )
        let me = try await AdminAPI.shared.me(token: newToken)

        token = newToken
        user = me
        account = trimmed
        errorMessage = nil
        defaults.set(trimmed, forKey: Keys.account)
        _ = KeychainStore.setPassword(newToken, for: Keys.token)
        if rememberPassword, let rawPassword, !rawPassword.isEmpty {
            _ = KeychainStore.setPassword(rawPassword, for: Keys.password)
        } else {
            KeychainStore.deletePassword(for: Keys.password)
        }
        AuditLog.shared.addEvent("后台登录成功：\(me.name)（\(trimmed)）· \(me.roleText)")
        return me
    }

    /// 手动写入已有 token（不走验证码）。
    func useManualToken(_ value: String) async -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入后台 token"
            return false
        }
        validating = true
        defer { validating = false }
        do {
            let me = try await AdminAPI.shared.me(token: trimmed)
            token = trimmed
            user = me
            errorMessage = nil
            _ = KeychainStore.setPassword(trimmed, for: Keys.token)
            AuditLog.shared.addEvent("后台手动 token 已生效：\(me.name)")
            return true
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "token 无效"
            return false
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func signOut(errorMessage message: String? = nil) {
        token = ""
        user = nil
        KeychainStore.deletePassword(for: Keys.token)
        if let message { errorMessage = message } else { errorMessage = nil }
        AuditLog.shared.addEvent("后台账号已退出")
    }

    func clearError() {
        errorMessage = nil
    }
}