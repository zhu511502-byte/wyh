import Foundation
import SwiftUI

// 学生页面使用的白底卡片 / 统计卡 / 筛选胶囊 / 分页条（回改学生界面 UI 时恢复）。
// 其余页面（教职工 / 请假 / 设置 / 登录）继续使用 Components.swift 中的原生简洁组件。

extension View {
    /// 白底卡片：白色圆角背景 + 细描边 + 轻阴影；卡片内容固定使用浅色语义，
    /// 避免深色模式下白底配浅色文字看不清。
    func whiteCard(cornerRadius: CGFloat = 18, shadow: Bool = true) -> some View {
        self
            .environment(\.colorScheme, .light)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.mayCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.8)
            )
            .shadow(
                color: Color.black.opacity(shadow ? 0.10 : 0),
                radius: shadow ? 10 : 0,
                x: 0,
                y: shadow ? 4 : 0
            )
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
            .whiteCard(cornerRadius: 22)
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
        .whiteCard(cornerRadius: 18, shadow: false)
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
        .whiteCard(cornerRadius: 20, shadow: false)
    }
}
