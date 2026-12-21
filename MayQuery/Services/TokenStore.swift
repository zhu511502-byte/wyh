import Foundation
import Combine
import CryptoKit

/// Token 与账号管理。
/// - `token` 始终表示当前生效的自定义 token（激活账号的 token，或手动输入的 token）。
/// - `accounts` 保存登录过的账号及其 token/资料，持久化在 UserDefaults。
/// - 可选密码保存在 Keychain（KeychainStore），不写入 UserDefaults 或导出文件。
final class TokenStore: ObservableObject {
    static let shared = TokenStore()

    private let defaults = UserDefaults.standard
    private let tokenKey = "mayToken"
    private let accountsKey = "mayAccounts"
    private let activeAccountKey = "mayActiveAccountId"

    @Published private(set) var token: String
    @Published private(set) var accounts: [SavedAccount]
    @Published private(set) var activeAccountId: UUID?
    let bundledDefaultToken: String

    private init() {
        let bundled = (Bundle.main.object(forInfoDictionaryKey: "MAYDefaultToken") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = (UserDefaults.standard.string(forKey: "mayToken") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var loadedAccounts: [SavedAccount] = []
        if let data = UserDefaults.standard.data(forKey: "mayAccounts"),
           let decoded = try? JSONDecoder().decode([SavedAccount].self, from: data) {
            loadedAccounts = decoded
        }
        var loadedActive: UUID?
        if let raw = UserDefaults.standard.string(forKey: "mayActiveAccountId") {
            loadedActive = UUID(uuidString: raw)
        }
        if let active = loadedActive, !loadedAccounts.contains(where: { $0.id == active }) {
            loadedActive = nil
        }

        self.bundledDefaultToken = bundled
        self.accounts = loadedAccounts
        self.activeAccountId = loadedActive
        if let active = loadedActive, let account = loadedAccounts.first(where: { $0.id == active }) {
            self.token = account.token
        } else {
            self.token = saved
        }
    }

    var activeAccount: SavedAccount? {
        guard let activeAccountId else { return nil }
        return accounts.first(where: { $0.id == activeAccountId })
    }

    /// 实际用于请求的 token：账号/手动 token 优先，其次内置。
    var effectiveToken: String {
        token.isEmpty ? bundledDefaultToken : token
    }

    var source: String {
        if let active = activeAccount {
            return "账号：\(active.displayName)（\(active.maskedAccount)）"
        }
        if token.isEmpty { return bundledDefaultToken.isEmpty ? "未设置" : "内置（MAYDefaultToken）" }
        return "手动 Token（本机保存）"
    }

    var hasToken: Bool { !effectiveToken.isEmpty }

    /// 手动保存 token：退出账号激活状态，改为手动 Token 模式。
    func save(_ newValue: String) {
        let value = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        activeAccountId = nil
        token = value
        if value.isEmpty {
            defaults.removeObject(forKey: tokenKey)
        } else {
            defaults.set(value, forKey: tokenKey)
        }
        persistAccounts()
    }

    func clear() {
        token = ""
        activeAccountId = nil
        defaults.removeObject(forKey: tokenKey)
        persistAccounts()
    }

    /// 登录成功：新增或更新账号，设为当前账号，并同步 token。
    @discardableResult
    func saveLogin(account: String, password: String?, rememberPassword: Bool, result: LoginResult) -> SavedAccount {
        let trimmed = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        let saved: SavedAccount
        if let index = accounts.firstIndex(where: { $0.account.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            accounts[index].update(from: result.user, token: result.token, now: now)
            saved = accounts[index]
        } else {
            let newAccount = SavedAccount(account: trimmed, token: result.token, user: result.user, now: now)
            accounts.append(newAccount)
            saved = newAccount
        }

        if rememberPassword, let password, !password.isEmpty {
            _ = KeychainStore.setPassword(password, for: trimmed)
        } else if !rememberPassword {
            KeychainStore.deletePassword(for: trimmed)
        }

        activeAccountId = saved.id
        token = result.token
        defaults.set(token, forKey: tokenKey)
        persistAccounts()
        return saved
    }

    func switchTo(_ account: SavedAccount) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        activeAccountId = accounts[index].id
        token = accounts[index].token
        defaults.set(token, forKey: tokenKey)
        persistAccounts()
    }

    func remove(_ account: SavedAccount) {
        KeychainStore.deletePassword(for: account.account)
        accounts.removeAll(where: { $0.id == account.id })
        if activeAccountId == account.id {
            if let next = accounts.first {
                activeAccountId = next.id
                token = next.token
                defaults.set(token, forKey: tokenKey)
            } else {
                activeAccountId = nil
                token = ""
                defaults.removeObject(forKey: tokenKey)
            }
        }
        persistAccounts()
    }

    func password(for account: String) -> String? {
        KeychainStore.password(for: account)
    }

    func setRememberedPassword(_ password: String?, for account: String) {
        if let password, !password.isEmpty {
            _ = KeychainStore.setPassword(password, for: account)
        } else {
            KeychainStore.deletePassword(for: account)
        }
    }

    private func persistAccounts() {
        if let data = try? JSONEncoder().encode(accounts) {
            defaults.set(data, forKey: accountsKey)
        } else {
            defaults.removeObject(forKey: accountsKey)
        }
        if let activeAccountId {
            defaults.set(activeAccountId.uuidString, forKey: activeAccountKey)
        } else {
            defaults.removeObject(forKey: activeAccountKey)
        }
    }

    /// 用于缓存隔离：不暴露 token 本身，仅取 SHA-256 前 8 位十六进制。
    static func tokenTag(_ token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8))
        return digest.prefix(4).map { String(format: "%02x", $0) }.joined()
    }
}
