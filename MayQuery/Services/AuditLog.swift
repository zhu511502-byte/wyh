import Foundation
import Combine

struct AuditEntry: Identifiable, Codable, Hashable {
    let id: String
    let time: Date
    let method: String
    let path: String
    let code: Int?
    let durationMs: Int
    let message: String
}

/// 操作日志：只保存方法、路径、耗时、状态码与脱敏后的说明，不保存 token、完整身份证、手机号。
final class AuditLog: ObservableObject {
    static let shared = AuditLog()

    @Published private(set) var entries: [AuditEntry] = []

    private let maxEntries = 400
    private let writeQueue = DispatchQueue(label: "com.may.studentquery.audit.write", qos: .utility)

    private init() {
        load()
    }

    private var fileURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("audit_log.json")
    }

    func record(method: String, path: String, code: Int?, durationMs: Int, message: String) {
        let clean = AuditLog.sanitize(message)
        let entry = AuditEntry(
            id: UUID().uuidString,
            time: Date(),
            method: method,
            path: path,
            code: code,
            durationMs: durationMs,
            message: String(clean.prefix(300))
        )
        DispatchQueue.main.async { [weak self] in
            self?.append(entry)
        }
    }

    func addEvent(_ message: String) {
        let clean = AuditLog.sanitize(message)
        let entry = AuditEntry(
            id: UUID().uuidString,
            time: Date(),
            method: "EVENT",
            path: "approve",
            code: nil,
            durationMs: 0,
            message: String(clean.prefix(300))
        )
        DispatchQueue.main.async { [weak self] in
            self?.append(entry)
        }
    }

    func clear() {
        entries.removeAll()
        persist([])
    }

    private func append(_ entry: AuditEntry) {
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        persist(entries)
    }

    private func persist(_ snapshot: [AuditEntry]) {
        guard let url = fileURL else { return }
        writeQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func load() {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([AuditEntry].self, from: data) else {
            return
        }
        entries = Array(decoded.prefix(maxEntries))
    }

    static func sanitize(_ text: String) -> String {
        var out = text
        // 18 位身份证号（含末位 X）
        out = out.replacingOccurrences(of: "(?<![0-9])\\d{17}[0-9Xx](?![0-9])", with: "[身份证已脱敏]", options: .regularExpression)
        // 11 位手机号
        out = out.replacingOccurrences(of: "(?<![0-9])1\\d{10}(?![0-9])", with: "[手机号已脱敏]", options: .regularExpression)
        // token 键值
        out = out.replacingOccurrences(of: "(?i)(token[-_A-Za-z]*\\s*[:=]\\s*)[A-Za-z0-9._-]{8,}", with: "$1[已脱敏]", options: .regularExpression)
        return out
    }
}
