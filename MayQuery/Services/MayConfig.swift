import Foundation
import SwiftUI

enum MayConfig {
    static let baseURLString = "https://baian-api.910ge.com"
    static let tenantId = "wyh_jsxy"
    static let tokenHeader = "token-MAY_ATTENDANCE"
    static let imageHostWhitelist: Set<String> = ["jxfwlvroad1.oss-cn-chengdu.aliyuncs.com"]
    static let maxImageBytes = 12 * 1024 * 1024
    static let apiTimeout: TimeInterval = 20

    static let flowId = "p0xmc8w1795504813442"
    static let processType = "js_student_out_school_leave"

    static let appVersion: String = {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }()

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = format
        return formatter
    }

    static func dateString(_ date: Date) -> String {
        formatter("yyyy-MM-dd").string(from: date)
    }

    static func todayString() -> String {
        dateString(Date())
    }

    static func nowString() -> String {
        formatter("yyyy-MM-dd HH:mm:ss").string(from: Date())
    }

    static func timestampString(_ date: Date) -> String {
        formatter("yyyy-MM-dd HH:mm:ss").string(from: date)
    }

    static func timeString(_ date: Date) -> String {
        formatter("HH:mm:ss").string(from: date)
    }

    static func validateImageURL(_ urlString: String) throws -> URL {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(), scheme == "https",
              let host = url.host?.lowercased(),
              imageHostWhitelist.contains(host) else {
            throw APIError.imageRejected("图片地址不在允许的主机列表")
        }
        return url
    }
}

enum PII {
    static func idCard(_ value: String) -> String {
        let chars = Array(value)
        guard chars.count > 8 else { return value }
        let head = String(chars.prefix(4))
        let tail = String(chars.suffix(4))
        return head + String(repeating: "*", count: chars.count - 8) + tail
    }

    static func phone(_ value: String) -> String {
        let chars = Array(value)
        guard chars.count >= 7 else { return value }
        let head = String(chars.prefix(3))
        let tail = String(chars.suffix(4))
        return head + String(repeating: "*", count: chars.count - 7) + tail
    }

    static func name(_ value: String) -> String {
        let chars = Array(value)
        guard chars.count > 1 else { return value }
        return String(chars.first!) + String(repeating: "*", count: chars.count - 1)
    }
}

enum StatusLabels {
    static func dayStatusLabel(_ code: String, fallback: String = "") -> String {
        if !fallback.isEmpty { return fallback }
        switch code {
        case "ON_TIME": return "正常"
        case "LATE": return "迟到"
        case "LEAVE": return "请假"
        case "ABSENT": return "缺勤"
        case "MISS_CARD": return "缺卡"
        default: return code.isEmpty ? "未知" : code
        }
    }

    static func leaveStatusColorName(_ status: Int) -> String {
        switch status {
        case 1: return "orange"
        case 2: return "green"
        case 3: return "gray"
        case 4: return "red"
        default: return "secondary"
        }
    }
}
