import Foundation
import SwiftUI

@MainActor
struct StudentQueryView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = StudentViewModel()

    @State private var showToken = false
    @State private var showExportConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    filterBar

                    if let errorMessage = vm.errorMessage {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }

                    statsSection

                    SectionTitle(
                        title: "学生列表",
                        subtitle: "共 \(vm.rows.count) 条 · 筛选后 \(vm.filteredRows.count) 人",
                        icon: "list.bullet.rectangle"
                    )

                    if vm.loading && vm.rows.isEmpty {
                        LoadingRow(text: "正在拉取全校学生考勤（每页 200 条，并发 6）…")
                    } else if vm.filteredRows.isEmpty {
                        EmptyStateView(
                            title: "没有匹配的学生",
                            subtitle: vm.rows.isEmpty ? "点击右上角刷新按钮拉取当日数据" : "调整关键词、班级或状态筛选",
                            icon: "person.crop.circle.badge.questionmark"
                        )
                    } else {
                        ForEach(vm.pagedNumbered) { numbered in
                            NavigationLink {
                                StudentDetailView(
                                    row: numbered.row,
                                    dateString: vm.dateString,
                                    vm: vm
                                )
                            } label: {
                                StudentRowCard(numbered: numbered, showFull: settings.showFullPII)
                            }
                            .buttonStyle(.plain)
                        }

                        PaginationBar(
                            page: $vm.page,
                            totalPages: vm.totalPages,
                            totalCount: vm.filteredRows.count,
                            pageSize: vm.pageSize
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
            .background(Color.mayBackground)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await vm.load(refresh: true)
            }
            .sheet(isPresented: $showToken) {
                TokenSheet {
                    Task { await vm.load(refresh: false) }
                }
            }
            .navigationTitle("五月花查询")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $vm.keyword, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索姓名 / 身份证 / studentId / 班级")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        settings.showFullPII.toggle()
                    } label: {
                        Image(systemName: settings.showFullPII ? "eye" : "eye.slash")
                    }
                    .accessibilityLabel(settings.showFullPII ? "当前显示完整身份证" : "当前脱敏显示身份证")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showExportConfirm = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("导出学生考勤归寝")
                    Button {
                        showToken = true
                    } label: {
                        Image(systemName: "key.fill")
                    }
                    .accessibilityLabel("Token 设置")
                    Button {
                        Task { await vm.load(refresh: true) }
                    } label: {
                        if vm.loading {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(vm.loading)
                    .accessibilityLabel("刷新")
                }
            }
            .task {
                await vm.boot()
            }
            .onChange(of: vm.selectedDate) { _ in
                Task { await vm.load(refresh: false) }
            }
            .onChange(of: tokenStore.token) { _ in
                vm.clear()
                Task { await vm.load(refresh: false) }
            }
            .sheet(isPresented: $vm.showShare) {
                if let url = vm.exportURL {
                    ShareSheet(items: [url])
                } else {
                    EmptyView()
                }
            }
            .alert("确认导出学生考勤归寝？", isPresented: $showExportConfirm) {
                Button("取消", role: .cancel) {}
                Button("导出") {
                    vm.exportFiltered()
                }
            } message: {
                Text("将导出当前筛选后的 \(vm.filteredRows.count) 名学生，生成 29 列 TSV（UTF-8 带 BOM），文件名 学生考勤归寝-\(vm.dateString).txt。文件包含完整身份证号等敏感信息，请妥善保管。")
            }
        }
    }

    private var classLabel: String {
        if vm.classId.isEmpty { return "全部班级" }
        return vm.classes.first(where: { $0.id == vm.classId })?.name ?? "已选班级"
    }

    private var statusLabel: String {
        if vm.statusFilter.isEmpty { return "全部状态" }
        return vm.statusOptions.first(where: { $0.code == vm.statusFilter })?.label ?? vm.statusFilter
    }

    private var filterBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "calendar").foregroundStyle(Color.mayPrimary)
                DatePicker("考勤日期", selection: $vm.selectedDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                Spacer()
                if let fetchedAt = vm.fetchedAt {
                    Text("拉取于 \(MayConfig.timeString(fetchedAt))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.mayCard))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Button("全部班级") { vm.classId = "" }
                        ForEach(vm.classes) { item in
                            Button(classMenuTitle(item)) { vm.classId = item.id }
                        }
                    } label: {
                        FilterChip(title: classLabel, active: !vm.classId.isEmpty, icon: "building.columns")
                    }

                    Menu {
                        Button("全部状态") { vm.statusFilter = "" }
                        ForEach(vm.statusOptions) { option in
                            Button("\(option.label)（\(option.count)）") { vm.statusFilter = option.code }
                        }
                    } label: {
                        FilterChip(title: statusLabel, active: !vm.statusFilter.isEmpty, icon: "line.3.horizontal.decrease.circle")
                    }

                    Button {
                        vm.keyword = ""
                        vm.classId = ""
                        vm.statusFilter = ""
                    } label: {
                        FilterChip(title: "清空筛选", active: false, icon: "xmark.circle")
                    }
                    .disabled(vm.keyword.isEmpty && vm.classId.isEmpty && vm.statusFilter.isEmpty)
                }
            }
        }
    }

    private func classMenuTitle(_ item: ClassInfo) -> String {
        var parts = [item.name]
        if !item.dept.isEmpty { parts.append(item.dept) }
        return parts.joined(separator: " · ")
    }

    private var statsSection: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ],
            spacing: 8
        ) {
            StatCard(title: "筛选人数", value: "\(vm.summary.total)", icon: "person.3.fill", color: .mayPrimary)
            StatCard(title: "正常节次", value: "\(vm.summary.normal)", icon: "checkmark.circle.fill", color: .green)
            StatCard(title: "迟到节次", value: "\(vm.summary.late)", icon: "clock.fill", color: .orange)
            StatCard(title: "请假节次", value: "\(vm.summary.leave)", icon: "doc.text.fill", color: .blue)
            StatCard(title: "缺卡节次", value: "\(vm.summary.miss)", icon: "xmark.octagon.fill", color: .purple)
            StatCard(title: "迟到分钟", value: "\(vm.summary.lateMinutes)", icon: "timer", color: .red)
        }
    }
}

struct StudentRowCard: View {
    let numbered: NumberedStudent
    let showFull: Bool

    var body: some View {
        let row = numbered.row
        HStack(alignment: .top, spacing: 10) {
            Text("\(numbered.index)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 28, alignment: .trailing)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(row.studentName.isEmpty ? "未知姓名" : row.studentName)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    StatusBadge(
                        text: StatusLabels.dayStatusLabel(row.dayStatus, fallback: row.dayStatusDesc),
                        color: DayStatusColor.color(for: row.dayStatus)
                    )
                }

                Text(showFull ? row.idCard : PII.idCard(row.idCard))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)

                HStack(spacing: 4) {
                    Image(systemName: "building.columns").font(.caption2)
                    Text(classLine(row))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    Text("正常 \(row.normalCount)").foregroundStyle(.green)
                    Text("迟到 \(row.lateCount)").foregroundStyle(.orange)
                    Text("请假 \(row.leaveCount)").foregroundStyle(.blue)
                    Text("缺卡 \(row.missCount)").foregroundStyle(.purple)
                    if row.totalMinutesLate > 0 {
                        Text("迟到 \(row.totalMinutesLate) 分").foregroundStyle(.orange)
                    }
                }
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.mayCard)
        )
    }

    private func classLine(_ row: StudentDayRecord) -> String {
        let admin = row.administrativeClassName
        let teaching = row.teachingClassName
        if !teaching.isEmpty && teaching != admin {
            return "\(admin) · 教学班 \(teaching)"
        }
        return admin.isEmpty ? "班级未知" : admin
    }
}
