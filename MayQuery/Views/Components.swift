import Foundation
import SwiftUI
import UIKit

extension Color {
    static let mayPrimary = Color(red: 29.0 / 255.0, green: 78.0 / 255.0, blue: 216.0 / 255.0)
    static let mayBackground = Color(UIColor.systemGroupedBackground)
    /// 学生页卡片统一白底（深色模式下也保持白底，卡片内容由 whiteCard 强制浅色语义保证可读）。
    static let mayCard = Color.white
}

enum DayStatusColor {
    static func color(for code: String) -> Color {
        switch code {
        case "ON_TIME": return .green
        case "LATE": return .orange
        case "LEAVE": return .indigo
        case "ABSENT": return .red
        case "MISS_CARD": return .purple
        default: return .gray
        }
    }

    static func icon(for code: String) -> String {
        switch code {
        case "ON_TIME": return "checkmark.circle"
        case "LATE": return "clock"
        case "LEAVE": return "calendar"
        case "ABSENT": return "xmark.circle"
        case "MISS_CARD": return "exclamationmark.circle"
        default: return "circle"
        }
    }

    static func courseColor(for status: String, desc: String) -> Color {
        let text = (status + desc).uppercased()
        if text.contains("ON_TIME") || desc.contains("正常") || desc.contains("准时") { return .green }
        if text.contains("LATE") || desc.contains("迟到") { return .orange }
        if text.contains("LEAVE") || desc.contains("请假") { return .indigo }
        if text.contains("ABSENT") || desc.contains("缺") || desc.contains("旷") { return .red }
        return .gray
    }

    static func courseIcon(for status: String, desc: String) -> String {
        let text = (status + desc).uppercased()
        if text.contains("ON_TIME") || desc.contains("正常") || desc.contains("准时") { return "checkmark.circle" }
        if text.contains("LATE") || desc.contains("迟到") { return "clock" }
        if text.contains("LEAVE") || desc.contains("请假") { return "calendar" }
        if text.contains("ABSENT") || desc.contains("缺") || desc.contains("旷") { return "xmark.circle" }
        return "circle"
    }
}

extension LeaveInstance {
    var statusColor: Color {
        switch status {
        case 1: return .orange
        case 2: return .green
        case 3: return .gray
        case 4: return .red
        default: return .secondary
        }
    }

    var statusSymbol: String {
        switch status {
        case 1: return "clock"
        case 2: return "checkmark.circle"
        case 3: return "arrow.uturn.backward.circle"
        case 4: return "xmark.circle"
        default: return "circle"
        }
    }
}

extension LeaveNode {
    var statusColor: Color {
        switch status {
        case 1: return .orange
        case 2, 4: return .green
        case 3: return .red
        default: return .gray
        }
    }

    var statusSymbol: String {
        switch status {
        case 0: return "circle"
        case 1: return "clock"
        case 2, 4: return "checkmark.circle"
        case 3: return "xmark.circle"
        default: return "circle"
        }
    }
}

/// 列表行：左侧图标 + 标题/副标题 + 右侧状态（对应预览稿 PreviewRow）。
struct PreviewRow<Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let subtitle: String
    let icon: String
    let trailing: Trailing

    init(title: String, subtitle: String, icon: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    text
                    trailing
                }
            } else {
                text
                Spacer(minLength: 4)
                trailing
            }
        }
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.body.weight(.medium))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// 状态文字：图标着色 + 文字次要色（对应预览稿 StatusText）。
struct StatusText: View {
    let title: String
    let icon: String
    let color: Color

    var body: some View {
        Label {
            Text(title).foregroundStyle(.secondary)
        } icon: {
            Image(systemName: icon).foregroundStyle(color)
        }
        .font(.footnote.weight(.medium))
    }
}

/// 空状态提示行（对应预览稿 PlaceholderRow）。
struct PlaceholderRow: View {
    let title: String
    let message: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// 考勤概览指标（对应预览稿 AttendanceMetric）。
struct MetricItem: Identifiable {
    let id: String
    let title: String
    let value: Int
    let icon: String
    let color: Color
}

struct MetricCell: View {
    let title: String
    let count: Int
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text("\(count)")
                .font(.title2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(count)")
    }
}

struct ErrorBanner: View {
    let message: String
    var retryTitle: String = "重试"
    var onRetry: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onRetry {
                Button(retryTitle, action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}

struct LoadingRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}

struct PaginationRow: View {
    @Binding var page: Int
    let totalPages: Int
    let totalCount: Int
    let pageSize: Int

    private var safeTotalPages: Int { max(1, totalPages) }
    private var safePage: Int { min(max(page, 1), safeTotalPages) }

    var body: some View {
        HStack {
            Button {
                if page > 1 { page -= 1 }
            } label: {
                Label("上一页", systemImage: "chevron.left")
            }
            .buttonStyle(.borderless)
            .disabled(page <= 1)

            Spacer()

            VStack(spacing: 2) {
                Text("第 \(safePage) / \(safeTotalPages) 页")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                Text("共 \(totalCount) 条 · 每页 \(pageSize) 条")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                if page < safeTotalPages { page += 1 }
            } label: {
                HStack(spacing: 3) {
                    Text("下一页")
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(.borderless)
            .disabled(page >= safeTotalPages)
        }
        .font(.footnote.weight(.semibold))
        .padding(.vertical, 2)
    }
}

/// 详情页可复制字段行：左标签、右值（可选中）+ 复制按钮。
struct CopyValueRow: View {
    let label: String
    let value: String
    let displayValue: String
    var monospaced = false

    @State private var copied = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(displayValue.isEmpty ? "—" : displayValue)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
            Button {
                UIPasteboard.general.string = value
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    copied = false
                }
            } label: {
                Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.footnote)
                    .foregroundStyle(copied ? Color.green : Color.indigo)
            }
            .buttonStyle(.borderless)
            .disabled(value.isEmpty)
            .accessibilityLabel("复制\(label)")
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = [.assignToContact, .addToReadingList]
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
