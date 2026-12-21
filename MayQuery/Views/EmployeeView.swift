import Foundation
import SwiftUI

@MainActor
struct EmployeeView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = EmployeeViewModel()

    @State private var showExportConfirm = false
    @State private var selectedEmployee: NumberedEmployee?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    headerCard

                    if let errorMessage = vm.errorMessage {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }

                    SectionTitle(
                        title: "教职工列表",
                        subtitle: "共 \(vm.rows.count) 名 · 筛选后 \(vm.filtered.count) 人",
                        icon: "person.2.fill"
                    )

                    if vm.loading && vm.rows.isEmpty {
                        LoadingRow(text: "正在拉取全校教职工（每页 200 条，并发 4）…")
                    } else if vm.filtered.isEmpty {
                        EmptyStateView(
                            title: "没有匹配的教职工",
                            subtitle: vm.rows.isEmpty ? "点击右上角刷新按钮拉取数据" : "尝试更换姓名 / 身份证 / 手机号 / uid / iid 关键词",
                            icon: "person.crop.circle.badge.questionmark"
                        )
                    } else {
                        ForEach(vm.pagedNumbered) { numbered in
                            Button {
                                selectedEmployee = numbered
                            } label: {
                                EmployeeRowCard(numbered: numbered, showFull: settings.showFullPII)
                            }
                            .buttonStyle(.plain)
                        }

                        PaginationBar(
                            page: $vm.page,
                            totalPages: vm.totalPages,
                            totalCount: vm.filtered.count,
                            pageSize: vm.pageSize
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
            .background(LiquidGlassBackground())
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await vm.load(refresh: true)
            }
            .sheet(isPresented: $vm.showShare) {
                if let url = vm.exportURL {
                    ShareSheet(items: [url])
                } else {
                    EmptyView()
                }
            }
            .navigationTitle("教职工查询")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $vm.keyword, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索姓名 / 身份证 / 手机号 / uid / iid")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        settings.showFullPII.toggle()
                    } label: {
                        Image(systemName: settings.showFullPII ? "eye" : "eye.slash")
                    }
                    .accessibilityLabel(settings.showFullPII ? "当前显示完整信息" : "当前脱敏显示")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showExportConfirm = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("导出教职工信息")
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
                await vm.bootstrapIfNeeded()
            }
            .onChange(of: tokenStore.token) { _ in
                vm.clear()
                Task { await vm.load(refresh: false) }
            }
            .sheet(item: $selectedEmployee) { numbered in
                EmployeeDetailSheet(numbered: numbered)
            }
            .alert("确认导出教职工信息？", isPresented: $showExportConfirm) {
                Button("取消", role: .cancel) {}
                Button("导出") {
                    vm.exportAllFiltered()
                }
            } message: {
                Text("将导出当前筛选后的 \(vm.filtered.count) 名教职工，生成 7 列 TSV（UTF-8 带 BOM），文件名 教职工信息.txt。文件包含完整身份证号与手机号，请妥善保管。")
            }
        }
    }

    private var headerCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("共 \(vm.rows.count) 名教职工")
                        .font(.headline)
                    Spacer()
                    if let fetchedAt = vm.fetchedAt {
                        Text("数据时间 \(MayConfig.timeString(fetchedAt))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("筛选后 \(vm.filtered.count) 人 · 每页 50 行 · 去重键 iid || uid || idCard")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("缓存 TTL 300 秒；刷新按钮强制重新拉取 3 页。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct EmployeeRowCard: View {
    let numbered: NumberedEmployee
    let showFull: Bool

    var body: some View {
        let employee = numbered.employee
        HStack(alignment: .top, spacing: 10) {
            Text("\(numbered.index)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 32, alignment: .trailing)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(employee.name.isEmpty ? "未知姓名" : employee.name)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                HStack(spacing: 12) {
                    Label(showFull ? employee.idCard : PII.idCard(employee.idCard), systemImage: "person.text.rectangle")
                    Label(showFull ? employee.telephone : PII.phone(employee.telephone), systemImage: "phone")
                }
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)

                Text("uid \(employee.uid) · iid \(employee.iid)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text("parentId \(employee.parentId)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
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
}

struct EmployeeDetailSheet: View {
    let numbered: NumberedEmployee

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let employee = numbered.employee
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CardView {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(employee.name.isEmpty ? "未知姓名" : employee.name)
                                        .font(.title3.weight(.bold))
                                    Text("序号 \(numbered.index) · 共 6 个字段")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    settings.showFullPII.toggle()
                                } label: {
                                    Label(settings.showFullPII ? "显示完整" : "已脱敏", systemImage: settings.showFullPII ? "eye" : "eye.slash")
                                        .font(.caption)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            Divider()

                            CopyValueRow(label: "姓名", value: employee.name, displayValue: employee.name)
                            CopyValueRow(
                                label: "身份证号",
                                value: employee.idCard,
                                displayValue: settings.showFullPII ? employee.idCard : PII.idCard(employee.idCard),
                                monospaced: true
                            )
                            CopyValueRow(
                                label: "手机号",
                                value: employee.telephone,
                                displayValue: settings.showFullPII ? employee.telephone : PII.phone(employee.telephone),
                                monospaced: true
                            )
                            CopyValueRow(label: "uid", value: employee.uid, displayValue: employee.uid, monospaced: true)
                            CopyValueRow(label: "iid", value: employee.iid, displayValue: employee.iid, monospaced: true)
                            CopyValueRow(label: "parentId", value: employee.parentId, displayValue: employee.parentId, monospaced: true)
                        }
                    }

                    CardView {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("说明", systemImage: "info.circle")
                                .font(.footnote.weight(.semibold))
                            Text("默认脱敏显示身份证号（前 4 后 4）与手机号（前 3 后 4）；点击字段右侧按钮复制的是完整值；导出文件始终输出完整值。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(12)
            }
            .background(LiquidGlassBackground())
            .navigationTitle("教职工详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
