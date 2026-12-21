import Foundation
import SwiftUI

@MainActor
struct LeaveDetailView: View {
    let instance: LeaveInstance
    let onChanged: () -> Void

    @StateObject private var vm: LeaveDetailViewModel
    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings

    @State private var showConfirm = false

    init(instance: LeaveInstance, onChanged: @escaping () -> Void) {
        self.instance = instance
        self.onChanged = onChanged
        _vm = StateObject(wrappedValue: LeaveDetailViewModel(instance: instance))
    }

    private var token: String { tokenStore.effectiveToken }

    private var candidateUpperBound: Int {
        UUIDv1CandidateGenerator(processInstanceId: instance.processInstanceId, maxMs: settings.candidateWindowMs)?.total ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                headerCard
                nodeSection
                formSection
                approveSection
            }
            .padding(12)
        }
        .background(LiquidGlassBackground())
        .navigationTitle("请假流程详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadAll()
        }
        .refreshable {
            await loadAll()
        }
        .onChange(of: vm.probeResult) { newValue in
            if newValue?.ok == true {
                onChanged()
            }
        }
        .onDisappear {
            vm.cancelProbe()
        }
        .alert("确认执行审批验证？", isPresented: $showConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认执行", role: .destructive) {
                vm.startProbe(token: token, maxMs: settings.candidateWindowMs)
            }
        } message: {
            Text(confirmMessage)
        }
    }

    private var confirmMessage: String {
        let nodeName = vm.activeNode?.name ?? "—"
        let approver = vm.approverSummary
        return """
        该操作会真实推进审批流程！
        processInstanceId：\(instance.processInstanceId)
        节点：\(nodeName)
        审批人：\(approver)
        请求：completeTask(approveResult=true, approveDesc=bypass-test, tenantId=\(MayConfig.tenantId))
        候选窗口：\(settings.candidateWindowMs) ms（约 \(candidateUpperBound) 个候选，并发 20，命中即停）
        """
    }

    private func loadAll() async {
        await vm.loadNodes(token: token)
        await vm.loadForm(token: token)
    }

    private var headerCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(instance.name.isEmpty ? "未命名流程" : instance.name)
                        .font(.headline)
                    Spacer(minLength: 4)
                    StatusBadge(text: instance.statusText, color: instance.statusColor)
                }
                InfoRow(label: "processInstanceId", value: instance.processInstanceId, monospaced: true)
                InfoRow(label: "flowId", value: instance.flowId, monospaced: true)
                InfoRow(label: "提交时间", value: instance.startTimeShow)
                InfoRow(label: "结束时间", value: instance.endTime ?? "—")
                InfoRow(label: "result", value: instance.result.map { String($0) } ?? "—")
                if let processType = instance.processType, !processType.isEmpty {
                    InfoRow(label: "processType", value: processType, monospaced: true)
                }
                if let reportStatus = instance.reportStatus, !reportStatus.isEmpty {
                    InfoRow(label: "reportStatus", value: reportStatus)
                }
                if let taskAssignShow = instance.taskAssignShow, !taskAssignShow.isEmpty {
                    InfoRow(label: "当前办理", value: taskAssignShow)
                }
            }
        }
    }

    private var nodeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(
                title: "审批节点",
                subtitle: vm.loadingNodes ? "加载中…" : "\(vm.nodes.count) 个节点",
                icon: "point.3.connected.trianglepath.dotted"
            )

            if let nodeError = vm.nodeError {
                ErrorBanner(message: nodeError, onRetry: {
                    Task { await vm.loadNodes(token: token) }
                })
            }

            if vm.loadingNodes && vm.nodes.isEmpty {
                LoadingRow(text: "加载审批节点（formatStartNodeShow）…")
            }

            if vm.nodes.isEmpty && !vm.loadingNodes && vm.nodeError == nil {
                EmptyStateView(title: "暂无节点数据", subtitle: "formatStartNodeShow 返回为空", icon: "point.3.filled.connected.trianglepath.dotted")
            }

            ForEach(vm.nodes) { node in
                LeaveNodeCard(node: node)
            }

            Button {
                Task { await vm.loadNodes(token: token) }
            } label: {
                Label("刷新节点", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(vm.loadingNodes)
        }
    }

    private var formSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(
                title: "请假表单",
                subtitle: vm.formDetail == nil ? nil : "getFormDetail",
                icon: "doc.text.fill"
            )

            if let formError = vm.formError {
                ErrorBanner(message: formError, onRetry: {
                    Task { await vm.loadForm(token: token) }
                })
            }

            if vm.loadingForm && vm.formDetail == nil {
                LoadingRow(text: "加载表单详情（getFormDetail）…")
            }

            if let formDetail = vm.formDetail {
                formDetailView(formDetail)
            } else if !vm.loadingForm && vm.formError == nil {
                Button {
                    Task { await vm.loadForm(token: token) }
                } label: {
                    Label("加载表单详情", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func formDetailView(_ detail: JSONValue) -> some View {
        let rows = detail.flattened()
        if rows.isEmpty {
            CardView {
                Text(detail.prettyPrinted.isEmpty ? "（空）" : detail.prettyPrinted)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            CardView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows.indices, id: \.self) { index in
                        let row = rows[index]
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.0)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(row.1.isEmpty ? "—" : row.1)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private var approveSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "审批验证", subtitle: "FR-12", icon: "checkmark.shield.fill")
            CardView {
                VStack(alignment: .leading, spacing: 10) {
                    Label("该操作会真实推进审批流程", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)

                    Text("由 processInstanceId 解析 UUIDv1（时间戳 / node / clockSeq），生成候选 taskId 并并发 20 探测 completeTask(approveResult=true)。仅对「审批中」流程可用，执行前需二次确认。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    InfoRow(label: "当前节点", value: vm.activeNode?.name ?? "—")
                    InfoRow(label: "审批人", value: vm.approverSummary)
                    InfoRow(label: "候选窗口", value: "\(settings.candidateWindowMs) ms（约 \(candidateUpperBound) 个候选）")

                    if instance.status != 1 {
                        Text("当前状态为「\(instance.statusText)」，不需要/不能审批验证。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if vm.isProbing {
                        probingView
                    } else {
                        Button {
                            showConfirm = true
                        } label: {
                            Label("尝试审批验证", systemImage: "play.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(instance.status != 1 || !tokenStore.hasToken)
                    }

                    if let result = vm.probeResult {
                        probeResultView(result)
                    }

                    if vm.verifying {
                        LoadingRow(text: "正在重新查询流程状态并刷新节点…")
                    }

                    if let verified = vm.verifiedStatus {
                        verifiedView(verified)
                    }
                }
            }
        }
    }

    private var probingView: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(vm.tried), total: Double(max(vm.totalCandidates, 1)))
                .tint(.orange)
            Text(vm.probeNote)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Text("已用 \(String(format: "%.1f", vm.probeElapsed))s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    vm.cancelProbe()
                } label: {
                    Label("停止探测", systemImage: "stop.circle")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func probeResultView(_ result: ProbeResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(
                result.ok ? "审批验证成功" : "审批验证未完成",
                systemImage: result.ok ? "checkmark.seal.fill" : "xmark.seal"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(result.ok ? .green : .orange)

            Text(result.message)
                .font(.caption)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let index = result.candidateIndex {
                Text("候选序号：\(index) · 用时 \(String(format: "%.2f", result.elapsed))s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill((result.ok ? Color.green : Color.orange).opacity(0.10)))
    }

    private func verifiedView(_ verified: LeaveInstance) -> some View {
        let passed = verified.status == 2 && verified.result == 1
        return VStack(alignment: .leading, spacing: 4) {
            Label(
                passed ? "状态校验通过：status=2 / result=1" : "状态校验结果",
                systemImage: passed ? "checkmark.circle.fill" : "info.circle.fill"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(passed ? .green : .orange)

            InfoRow(label: "status", value: "\(verified.status)（\(verified.statusText)）")
            InfoRow(label: "result", value: verified.result.map { String($0) } ?? "—")
            if let endTime = verified.endTime, !endTime.isEmpty {
                InfoRow(label: "endTime", value: endTime)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.green.opacity(0.08)))
    }
}

struct LeaveNodeCard: View {
    let node: LeaveNode

    var body: some View {
        CardView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(node.statusColor)
                    Text(node.name.isEmpty ? "未命名节点" : node.name)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    StatusBadge(text: node.statusText, color: node.statusColor)
                }

                if !node.placeholder.isEmpty {
                    Text("说明：\(node.placeholder)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !node.approvers.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(node.approvers) { approver in
                            HStack(spacing: 6) {
                                Image(systemName: "person.crop.circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(approver.name.isEmpty ? "未知审批人" : approver.name)
                                    .font(.footnote)
                                Text(approver.statusText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(approver.status == 4 ? .green : (approver.status == 3 ? .red : .orange))
                                Spacer()
                                if !approver.showTimeStr.isEmpty {
                                    Text(approver.showTimeStr)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if let operType = approver.operType, !operType.isEmpty {
                                    Text(operType)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if !node.comments.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(node.comments) { comment in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(commentHeader(comment))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(comment.desc.isEmpty ? "（无内容）" : comment.desc)
                                    .font(.footnote)
                            }
                        }
                    }
                }
            }
        }
    }

    private func commentHeader(_ comment: LeaveComment) -> String {
        let name = comment.userName.isEmpty ? "未知用户" : comment.userName
        if comment.showTimeStr.isEmpty { return name }
        return name + " · " + comment.showTimeStr
    }
}
