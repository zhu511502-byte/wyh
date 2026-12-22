import Foundation
import SwiftUI

/// 白底卡片中的键值行（用于巡课/检查报告详情）。
struct DataKeyValueRow: View {
    let label: String
    let value: String
    var monospaced = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 84, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 白底卡片中的照片缩略图横排，点击全屏预览。
struct DataPhotoRow: View {
    let title: String
    let urls: [String]
    let onPreview: (String) -> Void

    var body: some View {
        if !urls.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(urls.indices, id: \.self) { index in
                            Button {
                                onPreview(urls[index])
                            } label: {
                                SecureImageView(urlString: urls[index], size: CGSize(width: 72, height: 72))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

/// 服务端分页翻页条（白底卡片样式）。
struct ServerPager: View {
    let page: Int
    let totalPages: Int
    let totalCount: Int
    let pageSize: Int
    var loading: Bool = false
    let onPrevious: () -> Void
    let onNext: () -> Void

    private var safeTotalPages: Int { max(1, totalPages) }
    private var safePage: Int { min(max(page, 1), safeTotalPages) }

    var body: some View {
        HStack {
            Button(action: onPrevious) {
                Label("上一页", systemImage: "chevron.left")
            }
            .disabled(safePage <= 1 || loading)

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

            Button(action: onNext) {
                HStack(spacing: 3) {
                    Text("下一页")
                    Image(systemName: "chevron.right")
                }
            }
            .disabled(safePage >= safeTotalPages || loading)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .whiteCard(cornerRadius: 20, shadow: false)
    }
}

/// 列表顶部摘要卡（白底）。
struct DataSummaryHeader: View {
    let title: String
    let subtitle: String
    let icon: String
    var loading: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.mayPrimary)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if loading {
                ProgressView()
                    .scaleEffect(0.8)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 18, shadow: false)
    }
}

/// 数据列表统一错误提示。
struct DataErrorCard: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        ErrorBanner(message: message, onRetry: onRetry)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .whiteCard(cornerRadius: 18, shadow: false)
    }
}

/// 导航栏刷新按钮（加载中显示进度圈）。
struct RefreshButton: View {
    let loading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if loading {
                ProgressView()
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .disabled(loading)
        .accessibilityLabel("刷新")
    }
}

/// 元数据类 List 子页通用外壳，减少重复的加载/错误/空态处理。
@MainActor
struct MetadataListView<Item: Identifiable, Row: View>: View {
    @ObservedObject var vm: LoadableViewModel<Item>
    let emptyTitle: String
    let emptyMessage: String
    let emptyIcon: String
    let headerTitle: String
    let row: (Item) -> Row

    init(
        vm: LoadableViewModel<Item>,
        emptyTitle: String,
        emptyMessage: String,
        emptyIcon: String,
        headerTitle: String,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self._vm = ObservedObject(wrappedValue: vm)
        self.emptyTitle = emptyTitle
        self.emptyMessage = emptyMessage
        self.emptyIcon = emptyIcon
        self.headerTitle = headerTitle
        self.row = row
    }

    var body: some View {
        List {
            if let errorMessage = vm.errorMessage {
                Section {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await vm.load() }
                    })
                }
            }
            if vm.loading && vm.items.isEmpty {
                Section {
                    LoadingRow(text: "正在加载…")
                }
            } else if vm.items.isEmpty && vm.errorMessage == nil {
                Section {
                    PlaceholderRow(title: emptyTitle, message: emptyMessage, icon: emptyIcon)
                }
            } else if !vm.items.isEmpty {
                Section {
                    ForEach(vm.items) { item in
                        row(item)
                    }
                } header: {
                    Text("\(headerTitle) · \(vm.items.count) 条")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await vm.load()
        }
        .task {
            await vm.boot()
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                RefreshButton(loading: vm.loading) {
                    Task { await vm.load() }
                }
            }
        }
    }
}
