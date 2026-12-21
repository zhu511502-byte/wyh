import Foundation
import SwiftUI

@MainActor
struct LeaveConsoleView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @StateObject private var vm = LeaveViewModel()
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var filter = LeaveFilter.all

    private var requests: [LeaveInstance] {
        vm.items.filter { filter.includes($0.status) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("筛选") {
                    if typeSize.isAccessibilitySize {
                        filterPicker.pickerStyle(.menu)
                    } else {
                        filterPicker.pickerStyle(.segmented)
                    }
                }

                if let errorMessage = vm.errorMessage {
                    Section {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }
                }

                Section {
                    if vm.loading && vm.items.isEmpty {
                        LoadingRow(text: "正在拉取 queryInitiatedTaskList…")
                    } else if requests.isEmpty {
                        PlaceholderRow(
                            title: "暂无记录",
                            message: vm.items.isEmpty ? "使用学生 token 提交「周末离校请假」后，可在此查看节点。" : "可切换筛选查看其他记录。",
                            icon: "tray"
                        )
                    } else {
                        ForEach(requests) { item in
                            NavigationLink {
                                LeaveDetailView(instance: item) {
                                    Task { await vm.load(refresh: true) }
                                }
                            } label: {
                                PreviewRow(
                                    title: item.name.isEmpty ? "未命名流程" : item.name,
                                    subtitle: item.startTimeShow.isEmpty ? "时间未知" : item.startTimeShow,
                                    icon: "doc.text"
                                ) {
                                    StatusText(title: item.statusText, icon: item.statusSymbol, color: item.statusColor)
                                }
                            }
                        }
                    }
                } header: {
                    Text("请假记录 · \(requests.count) 条")
                } footer: {
                    Text(listFooter)
                }
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await vm.load(refresh: true)
            }
            .navigationTitle("请假记录")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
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
                    .accessibilityLabel("刷新流程列表")
                }
            }
            .task {
                await vm.bootstrapIfNeeded()
            }
            .onChange(of: tokenStore.token) { _ in
                vm.clear()
                Task { await vm.load(refresh: false) }
            }
        }
    }

    private var filterPicker: some View {
        Picker("记录范围", selection: $filter) {
            ForEach(LeaveFilter.allCases) { Text($0.title).tag($0) }
        }
    }

    private var listFooter: String {
        var parts = ["仅供查看；默认只读，审批验证需在详情页二次确认"]
        if let fetchedAt = vm.fetchedAt {
            parts.append("更新于 \(MayConfig.timeString(fetchedAt))")
        }
        return parts.joined(separator: " · ")
    }
}

private enum LeaveFilter: String, CaseIterable, Identifiable {
    case all, active, closed

    var id: Self { self }

    var title: String {
        switch self {
        case .all: return "全部"
        case .active: return "进行中"
        case .closed: return "已结束"
        }
    }

    func includes(_ status: Int) -> Bool {
        switch self {
        case .all: return true
        case .active: return status == 1
        case .closed: return status != 1
        }
    }
}
