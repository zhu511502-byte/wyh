import Foundation
import SwiftUI

// MARK: - 巡课记录（WX-10）

@MainActor
struct ClassInspectionView: View {
    @StateObject private var vm = ServerPagedViewModel<ClassInspectionRecord>(
        pageSize: 20,
        loader: { token, page, size in
            try await MayAPI.shared.fetchClassInspections(page: page, size: size, token: token)
        }
    )
    @State private var previewItem: ImagePreviewItem?
    @State private var detailRecord: ClassInspectionRecord?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if let errorMessage = vm.errorMessage {
                    DataErrorCard(message: errorMessage, onRetry: {
                        Task { await vm.load(resetPage: true) }
                    })
                }

                DataSummaryHeader(
                    title: "共 \(vm.total) 条巡课记录",
                    subtitle: "第 \(vm.page) / \(vm.totalPages) 页 · 每页 \(vm.pageSize) 条 · 接口 getAllSubmit",
                    icon: "checklist",
                    loading: vm.loading
                )

                if vm.loading && vm.rows.isEmpty {
                    LoadingRow(text: "正在拉取巡课记录…")
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whiteCard(cornerRadius: 18, shadow: false)
                } else if vm.rows.isEmpty {
                    EmptyStateView(
                        title: "暂无巡课记录",
                        subtitle: "接口 classInspection/getAllSubmit 返回空数据",
                        icon: "checklist"
                    )
                    .padding(12)
                    .whiteCard(cornerRadius: 18, shadow: false)
                } else {
                    ForEach(vm.rows) { record in
                        ClassInspectionCard(
                            record: record,
                            onPreview: { url in previewItem = ImagePreviewItem(url: url) },
                            onDetail: { detailRecord = record }
                        )
                    }

                    ServerPager(
                        page: vm.page,
                        totalPages: vm.totalPages,
                        totalCount: vm.total,
                        pageSize: vm.pageSize,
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
        .navigationTitle("巡课记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await vm.load(resetPage: true) }
                } label: {
                    if vm.loading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(vm.loading)
                .accessibilityLabel("刷新巡课记录")
            }
        }
        .task {
            await vm.boot()
        }
        .refreshable {
            await vm.load(resetPage: true)
        }
        .sheet(item: $detailRecord) { record in
            ClassInspectionDetailSheet(recordId: record.id)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }
}

struct ClassInspectionCard: View {
    let record: ClassInspectionRecord
    let onPreview: (String) -> Void
    let onDetail: () -> Void

    private var situationColor: Color {
        if record.situation.contains("正常") { return .green }
        if record.situation.contains("异常") || record.situation.contains("问题") { return .red }
        return .orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                    .font(.caption)
                    .foregroundStyle(Color.mayPrimary)
                Text(record.teachingCourse.isEmpty ? "未知课程" : record.teachingCourse)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                StatusBadge(
                    text: record.situation.isEmpty ? "—" : record.situation,
                    color: situationColor
                )
            }

            Text([record.teachingClass, record.teachingSection].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                if !record.teacherName.isEmpty {
                    Label(record.teacherName, systemImage: "person")
                }
                if !record.reporterName.isEmpty {
                    Label(record.reporterName, systemImage: "person.crop.circle")
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            HStack(spacing: 10) {
                Label(record.createTime.isEmpty ? "时间未知" : record.createTime, systemImage: "clock")
                if !record.deptName.isEmpty {
                    Label(record.deptName, systemImage: "building.columns")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ],
                spacing: 6
            ) {
                InspectionMiniMetric(title: "应到", value: "\(record.shouldAttend)")
                InspectionMiniMetric(title: "实到", value: "\(record.actualAttend)")
                InspectionMiniMetric(title: "请假", value: "\(record.leaveCount)")
                InspectionMiniMetric(title: "缺勤", value: "\(record.absentCount)")
                InspectionMiniMetric(title: "睡觉", value: "\(record.sleepCount)")
            }
            .padding(.top, 2)

            HStack(spacing: 6) {
                Text("出勤率")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(record.attendanceRateText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.mayPrimary)
                Spacer()
                Button(action: onDetail) {
                    Label("查看详情", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }

            if !record.scorePairs.isEmpty {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 6),
                        GridItem(.flexible(), spacing: 6),
                        GridItem(.flexible(), spacing: 6),
                        GridItem(.flexible(), spacing: 6)
                    ],
                    spacing: 6
                ) {
                    ForEach(record.scorePairs.indices, id: \.self) { index in
                        let pair = record.scorePairs[index]
                        VStack(spacing: 1) {
                            Text(pair.value)
                                .font(.footnote.weight(.semibold))
                            Text(pair.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(Color.mayPrimary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            DataPhotoRow(title: "巡课照片", urls: record.photoURLs, onPreview: onPreview)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 14)
    }
}

struct InspectionMiniMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

@MainActor
struct ClassInspectionDetailSheet: View {
    let recordId: String
    @Environment(\.dismiss) private var dismiss
    @State private var record: ClassInspectionRecord?
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var previewItem: ImagePreviewItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if loading {
                        LoadingRow(text: "正在加载巡课详情…")
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .whiteCard(cornerRadius: 18, shadow: false)
                    }
                    if let errorMessage {
                        DataErrorCard(message: errorMessage, onRetry: {
                            Task { await load() }
                        })
                    }
                    if let record {
                        headerCard(record)
                        attendanceCard(record)
                        if !record.scorePairs.isEmpty {
                            scoreCard(record)
                        }
                        if !record.photoURLs.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                DataPhotoRow(title: "巡课照片", urls: record.photoURLs) { url in
                                    previewItem = ImagePreviewItem(url: url)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .whiteCard(cornerRadius: 18)
                        }
                    }
                }
                .padding(12)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("巡课详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                await load()
            }
            .fullScreenCover(item: $previewItem) { item in
                FullscreenImageView(urlString: item.url) {
                    previewItem = nil
                }
            }
        }
    }

    private func headerCard(_ record: ClassInspectionRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(record.teachingCourse.isEmpty ? "未知课程" : record.teachingCourse)
                    .font(.headline)
                Spacer(minLength: 4)
                StatusBadge(text: record.situation.isEmpty ? "—" : record.situation, color: .indigo)
            }
            DataKeyValueRow(label: "教学班", value: record.teachingClass)
            DataKeyValueRow(label: "节次", value: record.teachingSection)
            DataKeyValueRow(label: "授课教师", value: record.teacherName)
            DataKeyValueRow(label: "巡课人", value: record.reporterName)
            DataKeyValueRow(label: "院系", value: record.deptName)
            DataKeyValueRow(label: "年级", value: record.grade)
            DataKeyValueRow(label: "时间", value: record.createTime)
            DataKeyValueRow(label: "记录 ID", value: record.id, monospaced: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 18)
    }

    private func attendanceCard(_ record: ClassInspectionRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("出勤统计")
                .font(.headline)
            DataKeyValueRow(label: "应到人数", value: "\(record.shouldAttend)")
            DataKeyValueRow(label: "实到人数", value: "\(record.actualAttend)")
            DataKeyValueRow(label: "请假人数", value: "\(record.leaveCount)")
            DataKeyValueRow(label: "缺勤人数", value: "\(record.absentCount)")
            DataKeyValueRow(label: "睡觉人数", value: "\(record.sleepCount)")
            DataKeyValueRow(label: "出勤率", value: record.attendanceRateText)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 18)
    }

    private func scoreCard(_ record: ClassInspectionRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("课堂评分")
                .font(.headline)
            ForEach(record.scorePairs.indices, id: \.self) { index in
                let pair = record.scorePairs[index]
                HStack {
                    Text(pair.label)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(pair.value)
                        .font(.footnote.weight(.semibold))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 18)
    }

    private func load() async {
        loading = true
        errorMessage = nil
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            loading = false
            return
        }
        do {
            record = try await MayAPI.shared.fetchClassInspectionDetail(id: recordId, token: token)
            loading = false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "加载巡课详情失败"
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}

// MARK: - 检查报告（WX-10）

@MainActor
struct CheckReportView: View {
    @StateObject private var vm = ServerPagedViewModel<CheckReportRecord>(
        pageSize: 20,
        loader: { token, page, size in
            try await MayAPI.shared.fetchCheckReports(page: page, size: size, token: token)
        }
    )
    @State private var previewItem: ImagePreviewItem?
    @State private var detailRecord: CheckReportRecord?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if let errorMessage = vm.errorMessage {
                    DataErrorCard(message: errorMessage, onRetry: {
                        Task { await vm.load(resetPage: true) }
                    })
                }

                DataSummaryHeader(
                    title: "共 \(vm.total) 条检查报告",
                    subtitle: "第 \(vm.page) / \(vm.totalPages) 页 · 每页 \(vm.pageSize) 条 · 接口 getAllCheckReport",
                    icon: "doc.text.magnifyingglass",
                    loading: vm.loading
                )

                if vm.loading && vm.rows.isEmpty {
                    LoadingRow(text: "正在拉取检查报告…")
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whiteCard(cornerRadius: 18, shadow: false)
                } else if vm.rows.isEmpty {
                    EmptyStateView(
                        title: "暂无检查报告",
                        subtitle: "接口 report/getAllCheckReport 返回空数据",
                        icon: "doc.text.magnifyingglass"
                    )
                    .padding(12)
                    .whiteCard(cornerRadius: 18, shadow: false)
                } else {
                    ForEach(vm.rows) { record in
                        CheckReportCard(
                            record: record,
                            onPreview: { url in previewItem = ImagePreviewItem(url: url) },
                            onDetail: { detailRecord = record }
                        )
                    }

                    ServerPager(
                        page: vm.page,
                        totalPages: vm.totalPages,
                        totalCount: vm.total,
                        pageSize: vm.pageSize,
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
        .navigationTitle("检查报告")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await vm.load(resetPage: true) }
                } label: {
                    if vm.loading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(vm.loading)
                .accessibilityLabel("刷新检查报告")
            }
        }
        .task {
            await vm.boot()
        }
        .refreshable {
            await vm.load(resetPage: true)
        }
        .sheet(item: $detailRecord) { record in
            CheckReportDetailSheet(recordId: record.id)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }
}

struct CheckReportCard: View {
    let record: CheckReportRecord
    let onPreview: (String) -> Void
    let onDetail: () -> Void

    private var statusColor: Color {
        let text = record.status + " " + record.statusName
        if text.contains("TODO") || text.contains("待") || text.contains("未处理") { return .orange }
        if text.contains("已") || text.contains("DONE") || text.contains("完成") { return .green }
        return .gray
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(Color.mayPrimary)
                Text(record.category.isEmpty ? "检查报告" : record.category)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                StatusBadge(text: record.statusText, color: statusColor)
            }

            if !record.location.isEmpty {
                Label(record.location, systemImage: "mappin.and.ellipse")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(record.question.isEmpty ? "（无问题描述）" : record.question)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !record.opinions.isEmpty {
                Label(record.opinions, systemImage: "text.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 10) {
                if !record.createUserName.isEmpty {
                    Label(record.createUserName, systemImage: "person")
                }
                if !record.processingResponsiblePersonName.isEmpty {
                    Label(record.processingResponsiblePersonName, systemImage: "person.badge.clock")
                }
                Spacer(minLength: 0)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            Label(record.createTime.isEmpty ? "时间未知" : record.createTime, systemImage: "clock")
                .font(.caption2)
                .foregroundStyle(.secondary)

            DataPhotoRow(title: "现场照片", urls: record.photoURLs, onPreview: onPreview)
            DataPhotoRow(title: "整改照片", urls: record.processingPhotoURLs, onPreview: onPreview)

            HStack {
                Spacer()
                Button(action: onDetail) {
                    Label("查看详情", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 14)
    }
}

@MainActor
struct CheckReportDetailSheet: View {
    let recordId: String
    @Environment(\.dismiss) private var dismiss
    @State private var record: CheckReportRecord?
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var previewItem: ImagePreviewItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if loading {
                        LoadingRow(text: "正在加载检查报告详情…")
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .whiteCard(cornerRadius: 18, shadow: false)
                    }
                    if let errorMessage {
                        DataErrorCard(message: errorMessage, onRetry: {
                            Task { await load() }
                        })
                    }
                    if let record {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Text(record.category.isEmpty ? "检查报告" : record.category)
                                    .font(.headline)
                                Spacer(minLength: 4)
                                StatusBadge(text: record.statusText, color: .indigo)
                            }
                            DataKeyValueRow(label: "位置", value: record.location)
                            DataKeyValueRow(label: "问题描述", value: record.question)
                            DataKeyValueRow(label: "整改意见", value: record.opinions)
                            DataKeyValueRow(label: "处理选项", value: record.processingOptions)
                            DataKeyValueRow(label: "责任人", value: record.processingResponsiblePersonName)
                            DataKeyValueRow(label: "上报人", value: record.createUserName)
                            DataKeyValueRow(label: "上报时间", value: record.createTime)
                            DataKeyValueRow(label: "状态", value: record.statusText)
                            DataKeyValueRow(label: "报告 ID", value: record.id, monospaced: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whiteCard(cornerRadius: 18)

                        if !record.photoURLs.isEmpty || !record.processingPhotoURLs.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                DataPhotoRow(title: "现场照片", urls: record.photoURLs) { url in
                                    previewItem = ImagePreviewItem(url: url)
                                }
                                DataPhotoRow(title: "整改照片", urls: record.processingPhotoURLs) { url in
                                    previewItem = ImagePreviewItem(url: url)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .whiteCard(cornerRadius: 18)
                        }
                    }
                }
                .padding(12)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("检查报告详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                await load()
            }
            .fullScreenCover(item: $previewItem) { item in
                FullscreenImageView(urlString: item.url) {
                    previewItem = nil
                }
            }
        }
    }

    private func load() async {
        loading = true
        errorMessage = nil
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            errorMessage = "请先设置 token-MAY-ATTENDANCE"
            loading = false
            return
        }
        do {
            record = try await MayAPI.shared.fetchCheckReportDetail(id: recordId, token: token)
            loading = false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "加载检查报告详情失败"
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}
