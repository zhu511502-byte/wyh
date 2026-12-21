import Foundation

/// 由 Flowable/UUIDv1 的 processInstanceId 推算候选 taskId。
///
/// 规则与规格书 5.7 一致：
/// - 同毫秒：t0 + j，j = 0...(9999 - sub)
/// - 后续毫秒：ms = t0ms + dm（dm = 1...maxMs），每个毫秒 k = 0..<256
/// - node（12 位）与 clockSeq（4 位）沿用 processInstanceId
struct UUIDv1CandidateGenerator: Sendable {
    static let epoch: UInt64 = 0x01b21dd213814000

    let timestamp: UInt64
    let node: String
    let clockSeq: String
    let subMillisecondTicks: UInt64
    let startMillisecond: UInt64
    let maxMs: Int
    let sameMillisecondCount: Int
    let total: Int

    init?(processInstanceId: String, maxMs: Int) {
        let hex = processInstanceId.lowercased().replacingOccurrences(of: "-", with: "")
        guard hex.count == 32 else { return nil }
        let chars = Array(hex)
        // 版本位（第 13 个十六进制字符）必须为 1，否则不是 UUIDv1。
        guard chars[12] == "1" else { return nil }
        guard let timeLow = UInt64(String(chars[0..<8]), radix: 16),
              let timeMid = UInt64(String(chars[8..<12]), radix: 16),
              let timeHiRaw = UInt64(String(chars[12..<16]), radix: 16) else {
            return nil
        }
        let timeHi = timeHiRaw & 0x0fff
        let ts = (timeHi << 48) | (timeMid << 32) | timeLow
        guard ts > Self.epoch else { return nil }
        let delta = ts - Self.epoch
        let boundedMaxMs = min(max(maxMs, 0), 5000)
        self.timestamp = ts
        self.node = String(chars[20..<32])
        self.clockSeq = String(chars[16..<20])
        self.subMillisecondTicks = delta % 10000
        self.startMillisecond = delta / 10000
        self.maxMs = boundedMaxMs
        let same = Int(10000 - subMillisecondTicks)
        self.sameMillisecondCount = same
        self.total = same + boundedMaxMs * 256
    }

    /// 第 index 个候选（0 开始），越界返回 nil。
    func candidate(at index: Int) -> String? {
        guard index >= 0, index < total else { return nil }
        if index < sameMillisecondCount {
            return Self.format(timestamp + UInt64(index), node: node, clockSeq: clockSeq)
        }
        let rest = index - sameMillisecondCount
        let dm = rest / 256 + 1
        let k = rest % 256
        guard dm <= maxMs else { return nil }
        let base = (startMillisecond + UInt64(dm)) * 10000 + Self.epoch
        return Self.format(base + UInt64(k), node: node, clockSeq: clockSeq)
    }

    static func format(_ ts: UInt64, node: String, clockSeq: String) -> String {
        let low = ts & 0xffff_ffff
        let mid = (ts >> 32) & 0xffff
        let hi = (ts >> 48) & 0x0fff
        return "\(hex(low, width: 8))-\(hex(mid, width: 4))-1\(hex(hi, width: 3))-\(clockSeq)-\(node)"
    }

    private static func hex(_ value: UInt64, width: Int) -> String {
        let text = String(value, radix: 16)
        if text.count >= width { return text }
        return String(repeating: "0", count: width - text.count) + text
    }
}
