import Foundation
import SwiftUI
import UIKit

extension Color {
    static let mayPrimary = Color(red: 29.0 / 255.0, green: 78.0 / 255.0, blue: 216.0 / 255.0)
    static let mayBackground = Color(UIColor.systemGroupedBackground)
    static let mayCard = Color(UIColor.secondarySystemGroupedBackground)
}

enum DayStatusColor {
    static func color(for code: String) -> Color {
        switch code {
        case "ON_TIME": return .green
        case "LATE": return .orange
        case "LEAVE": return .blue
        case "ABSENT": return .red
        case "MISS_CARD": return .purple
        default: return .gray
        }
    }

    static func courseColor(for status: String, desc: String) -> Color {
        let text = (status + desc).uppercased()
        if text.contains("ON_TIME") || desc.contains("正常") || desc.contains("准时") { return .green }
        if text.contains("LATE") || desc.contains("迟到") { return .orange }
        if text.contains("LEAVE") || desc.contains("请假") { return .blue }
        if text.contains("ABSENT") || desc.contains("缺") { return .red }
        return .gray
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
}

struct CardView<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(cornerRadius: 22)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String?
    var icon: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.mayPrimary)
            }
            Text(title).font(.headline)
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 4)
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
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption).foregroundStyle(color)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 18, tint: color, shadow: false)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct FilterChip: View {
    let title: String
    var active: Bool = false
    var icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.caption)
            }
            Text(title).font(.caption.weight(.medium)).lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            ZStack {
                Capsule(style: .continuous).fill(.ultraThinMaterial)
                if active {
                    Capsule(style: .continuous).fill(Color.mayPrimary.opacity(0.16))
                }
            }
        }
        .overlay(
            Capsule(style: .continuous).strokeBorder(
                LinearGradient(
                    colors: active
                        ? [Color.mayPrimary.opacity(0.65), Color.mayPrimary.opacity(0.25)]
                        : [Color.white.opacity(0.8), Color.white.opacity(0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
        .foregroundStyle(active ? Color.mayPrimary : Color.primary)
    }
}

struct EmptyStateView: View {
    let title: String
    let subtitle: String
    var icon: String = "tray"

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text(title).font(.subheadline.weight(.medium))
            Text(subtitle).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }
}

struct PaginationBar: View {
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
            .disabled(page <= 1)

            Spacer()

            VStack(spacing: 2) {
                Text("第 \(safePage) / \(safeTotalPages) 页").font(.footnote.weight(.medium))
                Text("共 \(totalCount) 条 · 每页 \(pageSize) 条").font(.caption2).foregroundStyle(.secondary)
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
            .disabled(page >= safeTotalPages)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glassSurface(cornerRadius: 20, shadow: false)
    }
}

struct CopyValueRow: View {
    let label: String
    let value: String
    let displayValue: String
    var monospaced = false

    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(displayValue.isEmpty ? "—" : displayValue)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                UIPasteboard.general.string = value
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    copied = false
                }
            } label: {
                Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.footnote)
                    .foregroundStyle(copied ? Color.green : Color.mayPrimary)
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

struct LoadingRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().scaleEffect(0.8)
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }
}
