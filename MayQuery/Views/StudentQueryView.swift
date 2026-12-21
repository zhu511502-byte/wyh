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
            List {
                filterSection

                if let errorMessage = vm.errorMessage {
                    Section {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }
                }

                overviewSection
                studentSection
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await vm.load(refresh: true)
            }
            .sheet(isPresented: $showToken) {
                TokenSheet {
                    Task { await vm.load(refresh: false) }
                }
            }
            .sheet(isPresented: $vm.showShare) {
                if let url = vm.exportURL {
                    ShareSheet(items: [url])
                } else {
                    EmptyView()
                }
            }
            .navigationTitle("学生考勤")
            .searchable(text: $vm.keyword, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索学生姓名")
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
                    .accessibilityLabel("账号与 Token")
                    Button {
                        Task { await vm.load(refresh: true) }
                    } label: {
                        if vm.loading {
                            ProgressView()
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

    // MARK: - 筛选

    private var filterSection: some View {
        Section("筛选") {
            DatePicker(selection: $vm.selectedDate, displayedComponents: .date) {
                Label("考勤日期", systemImage: "calendar")
            }

            Picker(selection: $vm.classId) {
                Text("全部班级").tag("")
                ForEach(vm.classes) { item in
                    Text(classMenuTitle(item)).tag(item.id)
                }
            } label: {
                Label("班级", systemImage: "building.2")
            }
            .pickerStyle(.menu)

            Picker(selection: $vm.statusFilter) {
                Text("全部状态").tag("")
                ForEach(vm.statusOptions) { option in
                    Text("\(option.label)（\(option.count)）").tag(option.code)
                }
            } label: {
                Label("状态", systemImage: "line.3.horizontal.decrease.circle")
            }
            .pickerStyle(.menu)
        }
    }

    // MARK: - 考勤概览

    private var metrics: [MetricItem] {
        let s = vm.summary
        return [
            MetricItem(id: "normal", title: "正常", value: s.normal, icon: "checkmark.circle", color: .green),
            MetricItem(id: "late", title: "迟到", value: s.late, icon: "clock", color: .orange),
            MetricItem(id: "leave", title: "请假", value: s.leave, icon: "calendar", color: .indigo),
            MetricItem(id: "miss", title: "缺卡", value: s.miss, icon: "exclamationmark.circle", color: .purple)
        ]
    }

    private var overviewSection: some View {
        Section {
            HStack(spacing: 0) {
                ForEach(metrics) { item in
                    MetricCell(title: item.title, count: item.value, icon: item.icon, color: item.color)
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("考勤概览")
        } footer: {
            Text(overviewFooter)
        }
    }

    private var overviewFooter: String {
        var parts = ["筛选 \(vm.summary.total) 人", "迟到合计 \(vm.summary.lateMinutes) 分钟"]
        if let fetchedAt = vm.fetchedAt {
            parts.append("数据更新于 \(MayConfig.timeString(fetchedAt))")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 学生名单

    private var studentSection: some View {
        Section {
            if vm.loading && vm.rows.isEmpty {
                LoadingRow(text: "正在拉取全校学生考勤…")
            } else if vm.filteredRows.isEmpty {
                PlaceholderRow(
                    title: "没有匹配的学生",
                    message: vm.rows.isEmpty ? "点击右上角刷新按钮拉取当日数据。" : "试试其他姓名、班级或考勤状态。",
                    icon: "magnifyingglass"
                )
                if vm.rows.isEmpty {
                    Button {
                        Task { await vm.load(refresh: true) }
                    } label: {
                        Label("重新加载", systemImage: "arrow.clockwise")
                    }
                } else {
                    Button("清除筛选") {
                        vm.keyword = ""
                        vm.classId = ""
                        vm.statusFilter = ""
                    }
                }
            } else {
                ForEach(vm.pagedNumbered) { numbered in
                    NavigationLink {
                        StudentDetailView(
                            row: numbered.row,
                            dateString: vm.dateString,
                            vm: vm
                        )
                    } label: {
                        PreviewRow(
                            title: numbered.row.studentName.isEmpty ? "未知姓名" : numbered.row.studentName,
                            subtitle: classLine(numbered.row),
                            icon: "person.crop.circle"
                        ) {
                            StatusText(
                                title: StatusLabels.dayStatusLabel(numbered.row.dayStatus, fallback: numbered.row.dayStatusDesc),
                                icon: DayStatusColor.icon(for: numbered.row.dayStatus),
                                color: DayStatusColor.color(for: numbered.row.dayStatus)
                            )
                        }
                    }
                }

                if vm.totalPages > 1 {
                    PaginationRow(
                        page: $vm.page,
                        totalPages: vm.totalPages,
                        totalCount: vm.filteredRows.count,
                        pageSize: vm.pageSize
                    )
                }
            }
        } header: {
            Text("学生名单 · \(vm.filteredRows.count) 人")
        } footer: {
            Text(listFooter)
        }
    }

    private var listFooter: String {
        var parts = ["共 \(vm.rows.count) 条"]
        if vm.totalPages > 1 {
            parts.append("第 \(min(max(vm.page, 1), vm.totalPages)) / \(vm.totalPages) 页 · 每页 \(vm.pageSize) 条")
        }
        return parts.joined(separator: " · ")
    }

    private func classMenuTitle(_ item: ClassInfo) -> String {
        var parts = [item.name]
        if !item.dept.isEmpty { parts.append(item.dept) }
        return parts.joined(separator: " · ")
    }

    private func classLine(_ row: StudentDayRecord) -> String {
        let admin = row.administrativeClassName
        let teaching = row.teachingClassName
        if !teaching.isEmpty && teaching != admin {
            return "\(admin.isEmpty ? "班级未知" : admin) · 教学班 \(teaching)"
        }
        return admin.isEmpty ? "班级未知" : admin
    }
}
