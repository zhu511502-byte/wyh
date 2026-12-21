import Foundation

/// 进程内 TTL 缓存；键中带 token 哈希，切换 token 后自然隔离。
actor MemoryCache {
    static let shared = MemoryCache()

    private struct Entry {
        let value: JSONValue
        let expiresAt: Date
    }

    private var entries: [String: Entry] = [:]
    private let maxEntries = 240

    private init() {}

    func get(_ key: String) -> JSONValue? {
        guard let entry = entries[key] else { return nil }
        if entry.expiresAt <= Date() {
            entries.removeValue(forKey: key)
            return nil
        }
        return entry.value
    }

    func set(_ key: String, value: JSONValue, ttl: TimeInterval) {
        if entries[key] == nil && entries.count >= maxEntries {
            evictExpired()
        }
        if entries[key] == nil && entries.count >= maxEntries {
            entries.removeAll()
        }
        entries[key] = Entry(value: value, expiresAt: Date().addingTimeInterval(ttl))
    }

    func clear() {
        entries.removeAll()
    }

    func count() -> Int {
        entries.count
    }

    private func evictExpired() {
        let now = Date()
        entries = entries.filter { $0.value.expiresAt > now }
    }
}
