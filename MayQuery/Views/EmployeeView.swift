import Foundation
import SwiftUI

@MainActor
struct EmployeeView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var vm = EmployeeViewModel()

    @State private var showExportConfirm = false

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = vm.errorMessage {
                    Section {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }
                }

                Section {
                    if vm.loading && vm.rows.isEmpty {
                        LoadingRow(text: "正在拉取全校教职工…")
                    } else if vm.filtered.isEmpty {
                        PlaceholderRow(
                            title: "没有匹配的教职工",
                            message: vm.rows.isEmpty ? "点击右上角刷新按钮拉取数据。" : "可以按姓名、身份证、手机号、uid、iid 搜索。",
                            icon: "magnifyingglass"
                        )
                        if vm.rows.isEmpty {
                            Button {
                                Task { await vm.load(refresh: true) }
                            } label: {
                                Label("重新加载", systemImage: "arrow.clockwise")
                            }
                        } else {
                            Button("清除搜索") { vm.keyword = "" }
                        }
                    } else {
                        ForEach(vm.pagedNumbered) { numbered in
                            NavigationLink {
                                EmployeeDetailView(numbered: numbered)
                            } label: {
                                PreviewRow(
                                    title: numbered.employee.name.isEmpty ? "未知姓名" : numbered.employee.name,
                                    subtitle: employeeSubtitle(numbered.employee),
                                    icon: "person.crop.circle"
                                ) {
                                    EmptyView()
                                }
                            }
                        }

                        if vm.totalPages > 1 {
                            PaginationRow(
                                page: $vm.page,
                                totalPages: vm.totalPages,
                                totalCount: vm.filtered.count,
                                pageSize: vm.pageSize
                            )
                        }
                    }
                } header: {
                    Text("教职工名录 · \(vm.filtered.count) 人")
                } footer: {
                    Text(listFooter)
                }
            }
            .listStyle(.insetGrouped)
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
            .navigationTitle("教职工")
            .searchable(text: $vm.keyword, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索姓名或证件号")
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
                await vm.bootstrapIfNeeded()
            }
            .onChange(of: tokenStore.token) { _ in
                vm.clear()
                Task { await vm.load(refresh: false) }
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

    private var listFooter: String {
        var parts = ["共 \(vm.rows.count) 名教职工"]
        if let fetchedAt = vm.fetchedAt {
            parts.append("数据时间 \(MayConfig.timeString(fetchedAt))")
        }
        if vm.totalPages > 1 {
            parts.append("第 \(min(max(vm.page, 1), vm.totalPages)) / \(vm.totalPages) 页 · 每页 \(vm.pageSize) 行")
        }
        return parts.joined(separator: " · ")
    }

    private func employeeSubtitle(_ employee: Employee) -> String {
        let id = settings.showFullPII ? employee.idCard : PII.idCard(employee.idCard)
        let phone = settings.showFullPII ? employee.telephone : PII.phone(employee.telephone)
        var parts: [String] = []
        if !id.isEmpty { parts.append(id) }
        if !phone.isEmpty { parts.append(phone) }
        if parts.isEmpty && !employee.uid.isEmpty { parts.append("uid \(employee.uid)") }
        return parts.isEmpty ? "教职工" : parts.joined(separator: " · ")
    }
}

struct EmployeeDetailView: View {
    let numbered: NumberedEmployee

    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let employee = numbered.employee
        List {
            Section("基本信息") {
                LabeledContent("姓名", value: employee.name.isEmpty ? "未知姓名" : employee.name)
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

            Section {
                LabeledContent("序号", value: "\(numbered.index)")
                LabeledContent("脱敏状态", value: settings.showFullPII ? "显示完整" : "已脱敏")
            } footer: {
                Text("默认脱敏显示身份证号（前 4 后 4）与手机号（前 3 后 4）；点击字段右侧按钮复制完整值；导出文件始终输出完整值。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(employee.name.isEmpty ? "教职工详情" : employee.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    settings.showFullPII.toggle()
                } label: {
                    Image(systemName: settings.showFullPII ? "eye" : "eye.slash")
                }
                .accessibilityLabel(settings.showFullPII ? "当前显示完整信息" : "当前脱敏显示")
            }
        }
    }
}
