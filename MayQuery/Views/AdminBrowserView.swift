import Foundation
import SwiftUI
import UIKit

// MARK: - 管理后台数据目录

@MainActor
struct AdminBrowserView: View {
    @EnvironmentObject private var session: AdminSession
    @State private var showLogin = false

    var body: some View {
        List {
            if session.hasToken {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                            .font(.title3)
                            .foregroundStyle(.indigo)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.displayName).font(.subheadline.weight(.semibold))
                            Text(session.user?.roleText ?? session.account)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("切换") { showLogin = true }
                            .font(.caption.weight(.semibold))
                    }
                }
            } else {
                Section {
                    Button {
                        showLogin = true
                    } label: {
                        Label("登录管理后台", systemImage: "person.badge.key.fill")
                    }
                }
            }

            ForEach(AdminRegistry.groupOrder, id: \.self) { group in
                Section(group) {
                    ForEach(AdminRegistry.datasets(inGroup: group)) { dataset in
                        NavigationLink {
                            AdminDatasetListView(dataset: dataset)
                        } label: {
                            AdminDatasetRow(dataset: dataset)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("管理后台")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            AdminLoginView()
                .environmentObject(session)
        }
        .task {
            if session.hasToken { await session.restore() }
        }
    }
}

struct AdminDatasetRow: View {
    let dataset: AdminDataset

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: dataset.icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.indigo)
                .frame(width: 22)
            Text(dataset.title)
                .font(.subheadline)
            Spacer()
        }
    }
}

// MARK: - 通用数据集列表

@MainActor
struct AdminDatasetListView: View {
    @EnvironmentObject private var session: AdminSession
    @EnvironmentObject private var settings: AppSettings

    @StateObject private var vm: AdminPagedViewModel
    @State private var previewItem: ImagePreviewItem?
    @State private var showLogin = false

    init(dataset: AdminDataset) {
        _vm = StateObject(wrappedValue: AdminPagedViewModel(dataset: dataset))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if !session.hasToken {
                    loginCard
                } else {
                    if vm.hasFilters { filterCard }

                    if let errorMessage = vm.errorMessage {
                        DataErrorCard(message: errorMessage, onRetry: {
                            Task { await vm.load(resetPage: true) }
                        })
                    }

                    DataSummaryHeader(
                        title: "共 \(vm.total) 条",
                        subtitle: "第 \(vm.page) / \(vm.totalPages) 页 · 每页 \(vm.dataset.pageSize) 条",
                        icon: vm.dataset.icon,
                        loading: vm.loading
                    )

                    content
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
        .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(vm.dataset.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                RefreshButton(loading: vm.loading) {
                    Task { await vm.load(resetPage: true) }
                }
            }
        }
        .refreshable {
            await vm.load(resetPage: true)
        }
        .task {
            if session.hasToken { await vm.boot() }
        }
        .onChange(of: session.token) { _ in
            Task { await vm.load(resetPage: true) }
        }
        .sheet(isPresented: $showLogin) {
            AdminLoginView()
                .environmentObject(session)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.loading && vm.rows.isEmpty {
            LoadingRow(text: "正在加载…")
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .whiteCard(cornerRadius: 18, shadow: false)
        } else if vm.rows.isEmpty {
            EmptyStateView(
                title: "没有数据",
                subtitle: "调整筛选条件后重试",
                icon: vm.dataset.icon
            )
            .padding(12)
            .whiteCard(cornerRadius: 18, shadow: false)
        } else {
            ForEach(vm.rows) { row in
                rowView(row)
            }

            ServerPager(
                page: vm.page,
                totalPages: vm.totalPages,
                totalCount: vm.total,
                pageSize: vm.dataset.pageSize,
                loading: vm.loading,
                onPrevious: { Task { await vm.go(to: vm.page - 1) } },
                onNext: { Task { await vm.go(to: vm.page + 1) } }
            )
        }
    }

    @ViewBuilder
    private func rowView(_ row: AdminRow) -> some View {
        if let detailPath = vm.dataset.detailPath {
            NavigationLink {
                AdminDetailView(dataset: vm.dataset, detailPath: detailPath, row: row)
            } label: {
                card(row)
            }
            .buttonStyle(.plain)
        } else if vm.dataset.id == "behaviorScores" {
            NavigationLink {
                AdminBehaviorDetailView(row: row)
            } label: {
                card(row)
            }
            .buttonStyle(.plain)
        } else {
            card(row)
        }
    }

    private func card(_ row: AdminRow) -> some View {
        AdminRecordCard(
            row: row,
            columns: vm.dataset.columns,
            showFullPII: settings.showFullPII,
            onPreview: { url in previewItem = ImagePreviewItem(url: url) }
        )
    }

    private var loginCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 28))
                .foregroundStyle(.indigo)
            Text("需要管理员账号")
                .font(.subheadline.weight(.semibold))
            Button("登录管理后台") { showLogin = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .whiteCard(cornerRadius: 18, shadow: false)
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(vm.dataset.filters) { filter in
                filterRow(filter)
            }

            HStack(spacing: 10) {
                Spacer()
                Button("查询") {
                    Task { await vm.load(resetPage: true) }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(vm.loading)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 18, shadow: false)
    }

    @ViewBuilder
    private func filterRow(_ filter: AdminFilterSpec) -> some View {
        switch filter.kind {
        case .text:
            HStack(spacing: 8) {
                Text(filter.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 96, alignment: .leading)
                TextField(filter.label, text: binding(for: filter.key))
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await vm.load(resetPage: true) }
                    }
            }
        case .select:
            HStack(spacing: 8) {
                Text(filter.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 96, alignment: .leading)
                Menu {
                    Button("全部") { vm.textValues[filter.key] = "" }
                    ForEach(filter.options, id: \.value) { option in
                        Button(option.label) { vm.textValues[filter.key] = option.value }
                    }
                } label: {
                    FilterChip(
                        title: selectedLabel(filter),
                        active: !(vm.textValues[filter.key] ?? "").isEmpty,
                        icon: "line.3.horizontal.decrease.circle"
                    )
                }
                Spacer()
            }
        case .dateRange:
            HStack(spacing: 8) {
                DatePicker("开始", selection: $vm.startDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                Text("至")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                DatePicker("结束", selection: $vm.endDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                Spacer()
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { vm.textValues[key] ?? "" },
            set: { vm.textValues[key] = $0 }
        )
    }

    private func selectedLabel(_ filter: AdminFilterSpec) -> String {
        let value = vm.textValues[filter.key] ?? ""
        if value.isEmpty { return filter.label }
        return filter.options.first(where: { $0.value == value })?.label ?? value
    }
}

// MARK: - 行卡片

struct AdminRecordCard: View {
    let row: AdminRow
    let columns: [AdminColumnSpec]
    let showFullPII: Bool
    let onPreview: (String) -> Void

    private var headline: String {
        guard let first = columns.first else { return "记录" }
        let value = row.text(first.key)
        return value.isEmpty ? "记录" : value
    }

    private var badgeColumn: AdminColumnSpec? {
        columns.dropFirst().first { $0.kind == .badge }
    }

    private var photoColumn: AdminColumnSpec? {
        columns.first { $0.kind == .photo && !row.text($0.key).isEmpty }
    }

    private var detailColumns: [AdminColumnSpec] {
        columns.filter { column in
            if column.key == columns.first?.key { return false }
            if column.kind == .badge || column.kind == .photo { return false }
            return !row.text(column.key).isEmpty
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(headline)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badgeColumn {
                    StatusBadge(
                        text: AdminEnum.label(row.text(badgeColumn.key)),
                        color: .indigo
                    )
                }
            }

            ForEach(detailColumns.prefix(5), id: \.key) { column in
                HStack(alignment: .top, spacing: 6) {
                    Text(column.label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .leading)
                    Text(display(column))
                        .font(.caption)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
            }

            if let photoColumn {
                HStack(spacing: 8) {
                    Button {
                        onPreview(row.text(photoColumn.key))
                    } label: {
                        SecureImageView(urlString: row.text(photoColumn.key), size: CGSize(width: 56, height: 56))
                    }
                    .buttonStyle(.plain)
                    Label(photoColumn.label, systemImage: "photo")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 14, shadow: false)
    }

    private func display(_ column: AdminColumnSpec) -> String {
        let raw = row.text(column.key)
        switch column.kind {
        case .pii:
            if showFullPII { return raw }
            if raw.count >= 15 { return PII.idCard(raw) }
            if raw.count >= 11 { return PII.phone(raw) }
            return raw
        case .badge:
            return AdminEnum.label(raw)
        default:
            return raw
        }
    }
}

// MARK: - 详情

@MainActor
struct AdminDetailView: View {
    let dataset: AdminDataset
    let detailPath: String
    let row: AdminRow

    @StateObject private var vm = AdminDetailViewModel()
    @State private var previewItem: ImagePreviewItem?
    @State private var copied = false

    private var json: JSONValue { vm.detail ?? row.json }

    private var rows: [(String, String)] {
        json.flattened().filter { !$0.1.isEmpty && $0.1 != "null" }
    }

    private var photos: [String] {
        var urls: [String] = []
        for key in dataset.photoKeys {
            let raw = row.text(key)
            if !raw.isEmpty { urls.append(contentsOf: DataText.splitImageURLs(raw)) }
        }
        return urls
    }

    var body: some View {
        List {
            if let errorMessage = vm.errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if !photos.isEmpty {
                Section {
                    DataPhotoRow(title: "照片", urls: photos) { url in
                        previewItem = ImagePreviewItem(url: url)
                    }
                }
            }

            Section {
                ForEach(Array(rows.enumerated()), id: \.offset) { entry in
                    LabeledContent(entry.element.0) {
                        Text(entry.element.1)
                            .font(.system(.caption, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                }
            } header: {
                Text("字段 · \(rows.count) 项")
            }

            Section {
                Button {
                    UIPasteboard.general.string = json.prettyPrinted
                    copied = true
                } label: {
                    Label(copied ? "已复制" : "复制 JSON", systemImage: "doc.on.doc")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await vm.load(dataset: dataset, id: row.id)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }
}

// MARK: - 操行分详情（本人学期分 + 扣分明细）

@MainActor
struct AdminBehaviorDetailView: View {
    @EnvironmentObject private var settings: AppSettings

    let row: AdminRow
    @StateObject private var vm: AdminPagedViewModel
    @State private var previewItem: ImagePreviewItem?

    init(row: AdminRow) {
        self.row = row
        let model = AdminPagedViewModel(dataset: AdminRegistry.behaviorDeduct)
        model.extraParams = ["userId": row.text("userId")]
        _vm = StateObject(wrappedValue: model)
    }

    private var scoreText: String {
        let raw = row.text("behaviorScore")
        return raw.isEmpty ? "—" : raw
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(row.text("name").isEmpty ? "学生" : row.text("name"))
                            .font(.headline)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(scoreText)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(Color.mayPrimary)
                            Text("操行分")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text([row.text("className"), row.text("majorName"), row.text("instructorName")]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(row.text("termName"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .whiteCard(cornerRadius: 18, shadow: false)

                SectionTitle(title: "加扣分明细", subtitle: "共 \(vm.total) 条", icon: "list.bullet")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 2)

                if let errorMessage = vm.errorMessage {
                    DataErrorCard(message: errorMessage, onRetry: {
                        Task { await vm.load(resetPage: true) }
                    })
                }

                if vm.loading && vm.rows.isEmpty {
                    LoadingRow(text: "正在加载…")
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whiteCard(cornerRadius: 18, shadow: false)
                } else if vm.rows.isEmpty {
                    EmptyStateView(
                        title: "暂无加扣分记录",
                        subtitle: "该学生在当前学期没有扣分或奖励明细",
                        icon: "minus.circle"
                    )
                    .padding(12)
                    .whiteCard(cornerRadius: 18, shadow: false)
                } else {
                    ForEach(vm.rows) { record in
                        AdminRecordCard(
                            row: record,
                            columns: AdminRegistry.behaviorDeduct.columns,
                            showFullPII: settings.showFullPII,
                            onPreview: { url in previewItem = ImagePreviewItem(url: url) }
                        )
                    }

                    ServerPager(
                        page: vm.page,
                        totalPages: vm.totalPages,
                        totalCount: vm.total,
                        pageSize: vm.dataset.pageSize,
                        loading: vm.loading,
                        onPrevious: { Task { await vm.go(to: vm.page - 1) } },
                        onNext: { Task { await vm.go(to: vm.page + 1) } }
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
        .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("操行分")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await vm.load(resetPage: true)
        }
        .task {
            await vm.boot()
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }
}