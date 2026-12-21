import Foundation

struct LeaveFormAttachment: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: String
}

struct LeaveFormField: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let type: String
    let value: String
    let icon: String
    let attachments: [LeaveFormAttachment]
    let isCompact: Bool
}

/// 解析 getFormDetail 的 formList，输出适合原生表单展示的字段（对应小程序「审批流程详情」表单样式）。
enum LeaveFormParser {
    private struct Option {
        let key: String
        let label: String
    }

    private static let attachmentTypes: Set<String> = ["uploadimage", "uploadfile", "upload", "file", "image"]
    private static let optionTypes: Set<String> = ["singleselect", "select", "radio", "selectcompany"]

    static func fields(from detail: JSONValue) -> [LeaveFormField] {
        guard let list = detail["formList"]?.arrayValue else { return [] }
        var fields: [LeaveFormField] = []
        var seen: [String: Int] = [:]

        for (index, item) in list.enumerated() {
            guard let dict = item.objectValue else { continue }
            let perm = dict.str("perm").uppercased()
            // 隐藏字段与小程序一致：perm=H 不展示。
            if perm == "H" { continue }

            let rawType = firstNonEmpty([dict.str("type"), dict.str("componentType")], fallback: "input")
            let type = rawType.lowercased()
            let label = firstNonEmpty([dict.str("label"), dict.str("name"), dict.str("title")], fallback: "字段 \(index + 1)")

            let props = dict["props"]?.objectValue ?? [:]
            let rawValue = props["value"] ?? dict["value"] ?? .null
            let options = parseOptions(props["options"] ?? dict["options"])
            let attachments = parseAttachments(rawValue, type: type)

            let rendered = attachments.isEmpty ? render(rawValue, type: type, options: options) : attachments.map(\.name).joined(separator: "、")
            let text = rendered.trimmingCharacters(in: .whitespacesAndNewlines)

            // 只读且为空的字段不占位，保持详情页简洁。
            if text.isEmpty && attachments.isEmpty && perm == "R" { continue }

            let baseId = firstNonEmpty([dict.str("id"), dict.str("fieldKey"), dict.str("field"), dict.str("key")], fallback: "field-\(index)")
            let count = (seen[baseId] ?? 0) + 1
            seen[baseId] = count
            let id = count == 1 ? baseId : "\(baseId)-\(count)"

            let compact = attachments.isEmpty && !text.isEmpty && text.count <= 16 && !text.contains("\n")
            fields.append(LeaveFormField(
                id: id,
                label: label,
                type: type,
                value: text,
                icon: icon(for: type),
                attachments: attachments,
                isCompact: compact
            ))
        }
        return fields
    }

    // MARK: - 值渲染

    private static func render(_ value: JSONValue, type: String, options: [Option]) -> String {
        switch value {
        case .null:
            return ""
        case .string(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "" }
            if optionTypes.contains(type),
               let hit = options.first(where: { $0.key == trimmed || $0.label == trimmed }) {
                return hit.label
            }
            return stripHTML(trimmed)
        case .int(let v):
            return String(v)
        case .double(let v):
            if v == v.rounded() && abs(v) < 1e15 { return String(format: "%.0f", v) }
            return String(v)
        case .bool(let b):
            return b ? "是" : "否"
        case .array(let arr):
            var parts: [String] = []
            for element in arr {
                switch element {
                case .string(let s):
                    let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty { continue }
                    if optionTypes.contains(type),
                       let hit = options.first(where: { $0.key == text || $0.label == text }) {
                        parts.append(hit.label)
                    } else {
                        parts.append(text)
                    }
                case .object(let d):
                    let key = firstNonEmpty([d.str("key"), d.str("id")], fallback: "")
                    var label = firstNonEmpty([d.str("label"), d.str("name"), d.str("employeeName"), d.str("value")], fallback: "")
                    if optionTypes.contains(type), !key.isEmpty, let hit = options.first(where: { $0.key == key }) {
                        label = hit.label
                    }
                    let final = label.isEmpty ? key : label
                    if !final.isEmpty { parts.append(final) }
                default:
                    if let text = element.stringValue, !text.isEmpty { parts.append(text) }
                }
            }
            return parts.joined(separator: "、")
        case .object(let d):
            let name = firstNonEmpty([d.str("name"), d.str("label"), d.str("employeeName"), d.str("value")], fallback: "")
            return name.isEmpty ? value.prettyPrinted : name
        }
    }

    private static func parseOptions(_ value: JSONValue?) -> [Option] {
        guard let value else { return [] }
        if let array = value.arrayValue {
            return array.compactMap { item in
                if let s = item.stringValue {
                    let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    return text.isEmpty ? nil : Option(key: text, label: text)
                }
                guard let d = item.objectValue else { return nil }
                let key = firstNonEmpty([d.str("key"), d.str("value"), d.str("id")], fallback: "")
                let label = firstNonEmpty([d.str("label"), d.str("value"), d.str("name")], fallback: key)
                return key.isEmpty && label.isEmpty ? nil : Option(key: key.isEmpty ? label : key, label: label.isEmpty ? key : label)
            }
        }
        if let dict = value.objectValue {
            return dict.keys.sorted().map { key in
                let label = dict[key]?.stringValue ?? key
                return Option(key: key, label: label.isEmpty ? key : label)
            }
        }
        return []
    }

    private static func parseAttachments(_ value: JSONValue, type: String) -> [LeaveFormAttachment] {
        guard attachmentTypes.contains(type) else { return [] }
        var items: [JSONValue] = []
        switch value {
        case .array(let arr):
            items = arr
        case .object:
            items = [value]
        case .string(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return [] }
            if trimmed.hasPrefix("[") || trimmed.hasPrefix("{") {
                if let data = trimmed.data(using: .utf8),
                   let parsed = try? JSONDecoder().decode(JSONValue.self, from: data) {
                    if let arr = parsed.arrayValue {
                        items = arr
                    } else if let obj = parsed.objectValue {
                        items = [.object(obj)]
                    }
                }
            }
            if items.isEmpty {
                items = trimmed
                    .split(separator: ",")
                    .map { JSONValue.string(String($0).trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
        default:
            return []
        }

        var result: [LeaveFormAttachment] = []
        for (index, item) in items.enumerated() {
            var url = ""
            var name = ""
            if let s = item.stringValue {
                url = s.trimmingCharacters(in: .whitespacesAndNewlines)
                name = fileName(from: url)
            } else if let d = item.objectValue {
                url = firstNonEmpty([d.str("url"), d.str("fileUrl"), d.str("downloadPath"), d.str("path"), d.str("value")], fallback: "")
                name = firstNonEmpty([d.str("name"), d.str("fileName"), d.str("originalName")], fallback: fileName(from: url))
            } else {
                continue
            }
            if url.isEmpty && name.isEmpty { continue }
            result.append(LeaveFormAttachment(
                id: "\(index)-\(url)",
                name: name.isEmpty ? "附件 \(index + 1)" : name,
                url: url
            ))
        }
        return result
    }

    private static func fileName(from urlString: String) -> String {
        guard !urlString.isEmpty, let url = URL(string: urlString) else { return "" }
        let last = url.lastPathComponent
        if last.isEmpty || last == "/" { return "" }
        return last.removingPercentEncoding ?? last
    }

    private static func stripHTML(_ text: String) -> String {
        guard text.contains("<"), text.contains(">") else { return text }
        var result = text
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            result = regex.stringByReplacingMatches(
                in: text,
                options: [],
                range: NSRange(text.startIndex..., in: text),
                withTemplate: ""
            )
        }
        result = result
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func icon(for type: String) -> String {
        switch type {
        case "uploadimage", "uploadfile", "upload", "file", "image":
            return "paperclip"
        case "selectuser", "selectmultiuser", "userselector", "selectdept", "selectmultidept", "deptselector":
            return "person.crop.circle"
        case "datetime", "date":
            return "calendar"
        case "singleselect", "select", "radio", "selectcompany":
            return "list.bullet"
        case "number", "money":
            return "number"
        case "textarea":
            return "text.alignleft"
        case "checkbox", "switch":
            return "checkmark.square"
        default:
            return "textformat"
        }
    }

    private static func firstNonEmpty(_ candidates: [String], fallback: String) -> String {
        for candidate in candidates {
            let text = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        return fallback
    }
}
