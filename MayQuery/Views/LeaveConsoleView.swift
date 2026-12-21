import Foundation
import SwiftUI

@MainActor
struct LeaveConsoleView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @StateObject private var vm = LeaveViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    introCard

                    if let errorMessage = vm.errorMessage {
                        ErrorBanner(message: errorMessage, onRetry: {
                            Task { await vm.load(refresh: true) }
                        })
                    }

                    SectionTitle(
                        title: "我发起的流程",
                        subtitle: subtitleText,
                        icon: "tray.full.fill"
                    )

                    if vm.loading && vm.items.isEmpty {
                        LoadingRow(text: "正在拉取 queryInitiatedTaskList…")
                    } else if vm.items.isEmpty {
                        EmptyStateView(
                            title: "暂无我发起的流程",
                            subtitle: "使用学生 token 提交「周末离校请假」后，可在此查看节点并做审批验证",
                            icon: "checklist"
                        )
                    } else {
                        ForEach(vm.items) { item in
                            NavigationLink {
                                LeaveDetailView(instance: item) {
                                    Task { await vm.load(refresh: true) }
                                }
                            } label: {
                                LeaveInstanceCard(instance: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
            .background(LiquidGlassBackground())
            .refreshable {
                await vm.load(refresh: true)
            }
            .navigationTitle("请假审批控制台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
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

    private var subtitleText: String {
        if let fetchedAt = vm.fetchedAt {
            return "\(vm.items.count) 条 · 更新于 \(MayConfig.timeString(fetchedAt))"
        }
        return "\(vm.items.count) 条"
    }

    private var introCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 6) {
                Label("默认只读，验证需二次确认", systemImage: "lock.shield.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.mayPrimary)
                Text("流程列表、审批节点与表单详情只读展示。「尝试审批验证」会真实推进审批流程（completeTask），仅在确认弹窗后执行，且只对「审批中」流程可用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct LeaveInstanceCard: View {
    let instance: LeaveInstance

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(instance.name.isEmpty ? "未命名流程" : instance.name)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                StatusBadge(text: instance.statusText, color: instance.statusColor)
            }

            Text(instance.processInstanceId)
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 10) {
                Label(instance.startTimeShow.isEmpty ? "时间未知" : instance.startTimeShow, systemImage: "clock")
                if let result = instance.result {
                    Text("result=\(result)")
                }
                if let reportStatus = instance.reportStatus, !reportStatus.isEmpty {
                    Text("report=\(reportStatus)")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            HStack(spacing: 4) {
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                Text("查看节点时间线、审批人与表单")
                    .font(.caption2)
                    .foregroundStyle(Color.mayPrimary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.mayCard)
        )
    }
}
