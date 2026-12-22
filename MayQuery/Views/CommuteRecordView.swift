import Foundation
import SwiftUI

@MainActor
struct CommuteRecordView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = CommuteViewModel()
    @State private var previewItem: ImagePreviewItem?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                filterCard

                if let errorMessage = vm.errorMessage {
                    DataErrorCard(message: errorMessage, onRetry: {
                        Task { await vm.load(resetPage: true) }
                    })
                }

                DataSummaryHeader(
                    title: "共 \(vm.total) 条打卡记录",
                    subtitle: "第 \(vm.page) / \(vm.totalPages) 页 · 每页 \(vm.pageSize) 条 · 日期 \(vm.dateString)",
                    icon: "person.crop.rectangle.stack",
                    loading: vm.loading
                )

                if vm.loading && vm.rows.isEmpty {
                    LoadingRow(text: "正在拉取打卡识别记录（每页 100 条）…")
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whiteCard(cornerRadius: 18, shadow: false)
                } else if vm.rows.isEmpty {
                    EmptyStateView(
                        title: "没有匹配的打卡记录",
                        subtitle: "调整日期、类型或姓名 / 证件号后重试",
                        icon: "person.crop.rectangle.stack"
                    )
                    .padding(12)
                    .whiteCard(cornerRadius: 18, shadow: false)
                } else {
                    ForEach(vm.rows) { record in
                        CommuteRecordCard(record: record, showFull: settings.showFullPII) {
                            previewItem = ImagePreviewItem(url: record.url)
                        }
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
        .navigationTitle("打卡识别记录")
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
                .accessibilityLabel("刷新打卡记录")
            }
        }
        .task {
            await vm.boot()
        }
        .onChange(of: vm.selectedDate) { _ in
            Task { await vm.load(resetPage: true) }
        }
        .onChange(of: vm.typeFilter) { _ in
            Task { await vm.load(resetPage: true) }
        }
        .refreshable {
            await vm.load(resetPage: true)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }

    private var filterCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .foregroundStyle(Color.mayPrimary)
                DatePicker("打卡日期", selection: $vm.selectedDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                Spacer()
                if let fetchedAt = vm.fetchedAt {
                    Text("拉取于 \(MayConfig.timeString(fetchedAt))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(CommuteType.options) { option in
                        Button(option.label) {
                            vm.typeFilter = option.code
                        }
                    }
                } label: {
                    FilterChip(
                        title: CommuteType.label(vm.typeFilter),
                        active: !vm.typeFilter.isEmpty,
                        icon: "line.3.horizontal.decrease.circle"
                    )
                }
                Text("打卡类型：\(CommuteType.label(vm.typeFilter))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("姓名 / 18 位身份证号", text: $vm.keyword)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit {
                        Task { await vm.search() }
                    }
                if !vm.keyword.isEmpty || !vm.appliedKeyword.isEmpty {
                    Button("清除") {
                        vm.clearKeyword()
                        Task { await vm.load(resetPage: true) }
                    }
                    .font(.caption.weight(.semibold))
                }
                Button("查询") {
                    Task { await vm.search() }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(vm.loading)
            }

            Text("学生 token 可读全量人员打卡与抓拍照片；输入教职工姓名或 18 位身份证号即可查教师打卡（WX-09）。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .whiteCard(cornerRadius: 18, shadow: false)
    }
}

struct CommuteRecordCard: View {
    let record: CommuteRecord
    let showFull: Bool
    let onPreview: () -> Void

    private var typeColor: Color {
        switch record.type {
        case "IN": return .blue
        case "OUT": return .teal
        case "ON_CLASS": return .indigo
        case "ON_DORMITORY": return .purple
        case "ON_WORK": return .green
        case "CANTEEN_DINING", "STUDENT_CANTEEN_DINING": return .orange
        default: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: CommuteType.symbol(record.type))
                    .font(.caption)
                    .foregroundStyle(typeColor)
                Text(record.personName.isEmpty ? "未知姓名" : record.personName)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                StatusBadge(text: record.typeLabel, color: typeColor)
            }

            Label(record.eventTime.isEmpty ? "时间未知" : record.eventTime, systemImage: "clock")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(showFull ? record.certNo : PII.idCard(record.certNo))
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            HStack(spacing: 10) {
                if !record.deviceName.isEmpty {
                    Label(record.deviceName, systemImage: "sensor.tag.radiowaves.forward")
                }
                if !record.channelName.isEmpty && record.channelName != record.deviceName {
                    Label(record.channelName, systemImage: "arrow.left.arrow.right")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if record.hasPhoto {
                Button(action: onPreview) {
                    HStack(spacing: 8) {
                        SecureImageView(urlString: record.url)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("抓拍照片")
                                .font(.footnote.weight(.medium))
                            Text("点击全屏查看")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            } else {
                Label("无抓拍照片", systemImage: "photo")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .whiteCard(cornerRadius: 14)
    }
}
