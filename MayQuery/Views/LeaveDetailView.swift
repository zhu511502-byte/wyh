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

    private var generator: UUIDv1CandidateGenerator? {
        UUIDv1CandidateGenerator(processInstanceId: instance.processInstanceId)
    }

    private var candidateUpperBound: Int {
        generator?.total ?? 0
    }

    private var approveDescText: String {
        let trimmed = settings.approveDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "完成审批" : trimmed
    }

    private var formFields: [LeaveFormField] {
        guard let detail = vm.formDetail else { return [] }
        return LeaveFormParser.fields(from: detail)
    }

    var body: some View {
        List {
            infoSection
            nodeSection
            formSection
            approveSection
        }
        .listStyle(.insetGrouped)
        .navigationTitle(instance.name.isEmpty ? "请假流程详情" : instance.name)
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
                vm.startProbe(token: token, approveDesc: approveDescText)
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
        请求：completeTask(approveResult=true, approveDesc=\(approveDescText), tenantId=\(MayConfig.tenantId))
        候选：三层共 \(candidateUpperBound) 个（A 层 191 · B 层 13,370 · C 层 61,696），并发 \(UUIDv1CandidateGenerator.concurrency)，命中即停
        """
    }

    private func loadAll() async {
        await vm.loadNodes(token: token)
        await vm.loadForm(token: token)
    }

    // MARK: - 流程信息

    private var infoSection: some View {
        Section("流程信息") {
            LabeledContent("状态") {
                StatusText(title: instance.statusText, icon: instance.statusSymbol, color: instance.statusColor)
            }
            CopyValueRow(
                label: "processInstanceId",
                value: instance.processInstanceId,
                displayValue: instance.processInstanceId,
                monospaced: true
            )
            CopyValueRow(label: "flowId", value: instance.flowId, displayValue: instance.flowId, monospaced: true)
            LabeledContent("提交时间", value: instance.startTimeShow.isEmpty ? "—" : instance.startTimeShow)
            if let endTime = instance.endTime, !endTime.isEmpty {
                LabeledContent("结束时间", value: endTime)
            }
            if let result = instance.result {
                LabeledContent("result", value: "\(result)")
            }
            if let processType = instance.processType, !processType.isEmpty {
                LabeledContent("processType", value: processType)
            }
            if let reportStatus = instance.reportStatus, !reportStatus.isEmpty {
                LabeledContent("reportStatus", value: reportStatus)
            }
            if let taskAssignShow = instance.taskAssignShow, !taskAssignShow.isEmpty {
                LabeledContent("当前办理", value: taskAssignShow)
            }
        }
    }

    // MARK: - 审批节点

    @ViewBuilder
    private var nodeSection: some View {
        Section {
            if let nodeError = vm.nodeError {
                ErrorBanner(message: nodeError, onRetry: {
                    Task { await vm.loadNodes(token: token) }
                })
            }

            if vm.loadingNodes && vm.nodes.isEmpty {
                LoadingRow(text: "加载审批节点…")
            }

            if vm.nodes.isEmpty && !vm.loadingNodes && vm.nodeError == nil {
                PlaceholderRow(title: "暂无节点数据", message: "formatStartNodeShow 返回为空。", icon: "point.3.connected.trianglepath.dotted")
            }

            ForEach(vm.nodes) { node in
                LeaveNodeRow(node: node)
            }

            Button {
                Task { await vm.loadNodes(token: token) }
            } label: {
                Label("刷新节点", systemImage: "arrow.clockwise")
            }
            .disabled(vm.loadingNodes)
        } header: {
            Text("审批节点\(vm.nodes.isEmpty ? "" : " · \(vm.nodes.count) 个")")
        }
    }

    // MARK: - 请假表单

    @ViewBuilder
    private var formSection: some View {
        Section {
            if let formError = vm.formError {
                ErrorBanner(message: formError, onRetry: {
                    Task { await vm.loadForm(token: token) }
                })
            }

            if vm.loadingForm && vm.formDetail == nil {
                LoadingRow(text: "加载表单详情…")
            }

            if let formDetail = vm.formDetail {
                if formDetail["formList"]?.arrayValue != nil {
                    let fields = formFields
                    if fields.isEmpty {
                        PlaceholderRow(
                            title: "表单暂无可展示字段",
                            message: "formList 为空，或字段均为隐藏 / 只读空值。",
                            icon: "doc.text"
                        )
                    } else {
                        ForEach(fields) { field in
                            LeaveFormFieldRow(field: field)
                        }
                    }
                } else {
                    let rows = fallbackRows(formDetail)
                    if rows.isEmpty {
                        Text(formDetail.prettyPrinted.isEmpty ? "（空）" : formDetail.prettyPrinted)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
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
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if !vm.loadingForm && vm.formError == nil {
                Button {
                    Task { await vm.loadForm(token: token) }
                } label: {
                    Label("加载表单详情", systemImage: "doc.text.magnifyingglass")
                }
            }
        } header: {
            HStack {
                Text("请假表单")
                Spacer()
                if vm.formDetail != nil && !formFields.isEmpty {
                    Text("共 \(formFields.count) 项")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func fallbackRows(_ detail: JSONValue) -> [(String, String)] {
        detail.flattened().filter { !$0.0.isEmpty && !$0.1.isEmpty }
    }

    // MARK: - 审批验证

    @ViewBuilder
    private var approveSection: some View {
        Section {
            Label("该操作会真实推进审批流程", systemImage: "exclamationmark.triangle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)

            Text("B 方案：由 processInstanceId 解析 UUIDv1（node / clockSeq / 时间戳 / subtick），按 A → B → C 三层枚举候选 taskId，并发 \(UUIDv1CandidateGenerator.concurrency) 探测 completeTask(approveResult=true, approveDesc=\(approveDescText))。仅对「审批中」流程可用，执行前需二次确认。")
                .font(.caption)
                .foregroundStyle(.secondary)

            LabeledContent("当前节点", value: vm.activeNode?.name ?? "—")
            LabeledContent("审批人", value: vm.approverSummary)
            LabeledContent("审批意见", value: approveDescText)

            if let generator {
                ForEach(generator.tiers) { tier in
                    LabeledContent(tier.title, value: "\(tier.detail) · \(tier.count) 个")
                }
                LabeledContent("候选总数", value: "\(candidateUpperBound) 个 · 命中即停")
            } else {
                Text("processInstanceId 不是合法的 UUIDv1，无法按 B 方案枚举候选。")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            if instance.status != 1 {
                Text("当前状态为「\(instance.statusText)」，该流程无需审批验证。")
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
                .disabled(instance.status != 1 || !tokenStore.hasToken || generator == nil)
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
        } header: {
            Text("审批验证")
        }
    }

    private var probingView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(vm.probeTier.isEmpty ? "探测中" : vm.probeTier)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                    .foregroundStyle(.orange)
                Spacer()
                Text("已用 \(String(format: "%.1f", vm.probeElapsed))s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(vm.tried), total: Double(max(vm.totalCandidates, 1)))
                .tint(.orange)
            Text(vm.probeNote)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(role: .destructive) {
                    vm.cancelProbe()
                } label: {
                    Label("停止探测", systemImage: "stop.circle")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 2)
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

            if result.tier != nil {
                Text(probeMeta(result))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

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

    private func probeMeta(_ result: ProbeResult) -> String {
        var parts: [String] = []
        if let tier = result.tier { parts.append("命中层级：\(tier) 层") }
        if let dm = result.dm { parts.append("dm=\(dm)") }
        if let n = result.n { parts.append("N=\(n)") }
        if let requests = result.requests { parts.append("请求 \(requests) 次") }
        return parts.joined(separator: " · ")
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

            LabeledContent("status", value: "\(verified.status)（\(verified.statusText)）")
            LabeledContent("result", value: verified.result.map { String($0) } ?? "—")
            if let endTime = verified.endTime, !endTime.isEmpty {
                LabeledContent("endTime", value: endTime)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.green.opacity(0.08)))
    }
}

struct LeaveNodeRow: View {
    let node: LeaveNode

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(node.name.isEmpty ? "未命名节点" : node.name)
                    .font(.body.weight(.medium))
                Spacer(minLength: 4)
                StatusText(title: node.statusText, icon: node.statusSymbol, color: node.statusColor)
            }

            if !node.placeholder.isEmpty {
                Text(node.placeholder)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(node.approvers) { approver in
                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(approver.name.isEmpty ? "未知审批人" : approver.name)
                        .font(.footnote)
                    Text(approver.statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(approverColor(approver.status))
                    Spacer(minLength: 4)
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

            if !node.comments.isEmpty {
                Divider()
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
        .padding(.vertical, 4)
    }

    private func approverColor(_ status: Int) -> Color {
        switch status {
        case 4: return .green
        case 3: return .red
        case 2: return .green
        default: return .orange
        }
    }

    private func commentHeader(_ comment: LeaveComment) -> String {
        let name = comment.userName.isEmpty ? "未知用户" : comment.userName
        if comment.showTimeStr.isEmpty { return name }
        return name + " · " + comment.showTimeStr
    }
}
