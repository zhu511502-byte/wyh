import Foundation
import Combine
import CryptoKit

final class TokenStore: ObservableObject {
    static let shared = TokenStore()

    private let defaults = UserDefaults.standard
    private let tokenKey = "mayToken"

    /// 页面中输入并保存的 token（本地 UserDefaults）。
    @Published private(set) var token: String
    /// 构建时通过 MAY_DEFAULT_TOKEN 注入的内置 token。
    let bundledDefaultToken: String

    private init() {
        let bundled = (Bundle.main.object(forInfoDictionaryKey: "MAYDefaultToken") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = (UserDefaults.standard.string(forKey: "mayToken") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.bundledDefaultToken = bundled
        self.token = saved
    }

    /// 实际用于请求的 token：自定义优先，其次内置。
    var effectiveToken: String {
        token.isEmpty ? bundledDefaultToken : token
    }

    var source: String {
        if effectiveToken.isEmpty { return "未设置" }
        if token.isEmpty { return "内置（MAY_DEFAULT_TOKEN）" }
        return "自定义（本机保存）"
    }

    var hasToken: Bool { !effectiveToken.isEmpty }

    func save(_ newValue: String) {
        let value = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        token = value
        if value.isEmpty {
            defaults.removeObject(forKey: tokenKey)
        } else {
            defaults.set(value, forKey: tokenKey)
        }
    }

    func clear() {
        token = ""
        defaults.removeObject(forKey: tokenKey)
    }

    /// 用于缓存隔离：不暴露 token 本身，仅取 SHA-256 前 8 位十六进制。
    static func tokenTag(_ token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8))
        return digest.prefix(4).map { String(format: "%02x", $0) }.joined()
    }
}
