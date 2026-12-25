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
    @State private var showAccounts = false
    @State private var teacherAccountId = ""

    init(instance: LeaveInstance, onChanged: @escaping () -> Void) {
        self.instance = instance
        self.onChanged = onChanged
        _vm = StateObject(wrappedValue: LeaveDetailViewModel(instance: instance))
    }

    private var token: String { tokenStore.effectiveToken }

    private var teacherAccounts: [SavedAccount] {
        tokenStore.accounts.filter { account in
            account.category == "HEAD_TEACHER"
                || account.category == "TEACHER"
                || account.categoryList.contains("HEAD_TEACHER")
                || account.categoryList.contains("TEACHER")
        }
    }

    private var selectedTeacher: SavedAccount? {
        teacherAccounts.first(where: { $0.id.uuidString == teacherAccountId }) ?? teacherAccounts.first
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
        .onChange(of: vm.approveResult) { newValue in
            if newValue?.ok == true {
                onChanged()
            }
        }
        .sheet(isPresented: $showAccounts) {
            TokenSheet { }
        }
        .alert("确认完成审批？", isPresented: $showConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认提交", role: .destructive) {
                Task { await vm.complete(studentToken: token, approveDesc: approveDescText) }
            }
        } message: {
            Text(confirmMessage)
        }
    }

    private var confirmMessage: String {
        let teacher = selectedTeacher?.displayName ?? "—"
        let taskId = vm.foundTask?.taskId ?? "—"
        let nodeName = vm.foundTask?.nodeName ?? (vm.activeNode?.name ?? "—")
        return """
        该操作会真实推进审批流程！
        processInstanceId：\(instance.processInstanceId)
        taskId（来自 \(teacher) 的待办）：\(taskId)
        节点：\(nodeName)
        请求：completeTask(approveResult=true, approveDesc=\(approveDescText), tenantId=\(MayConfig.tenantId))
        """
    }

    private func loadAll() async {
        if teacherAccountId.isEmpty {
            teacherAccountId = teacherAccounts.first?.id.uuidString ?? ""
        }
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

            Text("先用班主任账号只读查询待办拿到真实 taskId，再用当前 token 提交 completeTask；不做候选枚举。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if teacherAccounts.isEmpty {
                Button {
                    showAccounts = true
                } label: {
                    Label("登录班主任账号", systemImage: "person.badge.key")
                }
            } else {
                Picker("班主任账号", selection: $teacherAccountId) {
                    ForEach(teacherAccounts) { account in
                        Text("\(account.displayName)（\(account.maskedAccount)）").tag(account.id.uuidString)
                    }
                }
                .pickerStyle(.menu)
            }

            LabeledContent("当前节点", value: vm.activeNode?.name ?? "—")
            LabeledContent("审批人", value: vm.approverSummary)
            LabeledContent("审批意见", value: approveDescText)

            if instance.status != 1 {
                Text("当前状态为「\(instance.statusText)」，该流程无需审批。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if teacherAccounts.isEmpty {
                Text("需要先登录一个班主任账号（仅用于读取待办）。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    Task {
                        guard let teacher = selectedTeacher else { return }
                        await vm.lookupTodo(teacherToken: teacher.token, teacherName: teacher.displayName)
                    }
                } label: {
                    Label(vm.lookingUp ? "正在查询待办…" : "查询待办 taskId", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(vm.lookingUp || vm.completing)

                if !vm.lookupMessage.isEmpty {
                    Text(vm.lookupMessage)
                        .font(.footnote)
                        .foregroundStyle(lookupColor)
                        .textSelection(.enabled)
                }

                if let task = vm.foundTask {
                    LabeledContent("taskId", value: task.taskId)
                    LabeledContent("节点", value: task.nodeName.isEmpty ? "—" : task.nodeName)
                    LabeledContent("发起人", value: task.rootUserName.isEmpty ? "—" : task.rootUserName)

                    Button {
                        showConfirm = true
                    } label: {
                        Label(vm.completing ? "正在提交…" : "完成审批", systemImage: "checkmark.seal.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(vm.completing || !tokenStore.hasToken)
                }
            }

            if let result = vm.approveResult {
                approveResultView(result)
            }

            if vm.verifying {
                LoadingRow(text: "正在回查流程状态并刷新节点…")
            }

            if let verified = vm.verifiedStatus {
                verifiedView(verified)
            }
        } header: {
            Text("审批")
        }
    }

    private var lookupColor: Color {
        if vm.foundTask != nil { return .green }
        return vm.lookingUp ? Color.secondary : Color.orange
    }

    private func approveResultView(_ result: TodoApproveResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(
                result.ok ? "审批已提交" : "审批未完成",
                systemImage: result.ok ? "checkmark.seal.fill" : "xmark.seal"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(result.ok ? .green : .orange)

            Text(result.message)
                .font(.caption)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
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
