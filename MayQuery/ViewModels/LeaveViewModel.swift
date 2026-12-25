import Foundation
import Combine

@MainActor
final class LeaveViewModel: ObservableObject {
    @Published var items: [LeaveInstance] = []
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var fetchedAt: Date?
    private var loadGeneration = 0

    func bootstrapIfNeeded() async {
        guard items.isEmpty, !loading else { return }
        await load(refresh: false)
    }

    func load(refresh: Bool) async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            loadGeneration += 1
            loading = false
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            items = []
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        loading = true
        errorMessage = nil
        do {
            let fetched = try await MayAPI.shared.fetchLeaves(token: token, refresh: refresh)
            guard generation == loadGeneration else { return }
            items = fetched
            fetchedAt = Date()
            loading = false
        } catch let error as APIError {
            guard generation == loadGeneration else { return }
            if case .unauthorized = error {
                errorMessage = "Token 失效，请重新设置"
                items = []
            } else {
                errorMessage = error.errorDescription ?? "加载请假流程失败"
            }
            loading = false
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = error.localizedDescription
            loading = false
        }
    }

    func clear() {
        items = []
        fetchedAt = nil
        errorMessage = nil
    }
}

/// A 方案审批结果（班主任待办取 taskId + 学生 token 完成审批）。
struct TodoApproveResult: Equatable {
    let ok: Bool
    let taskId: String?
    let message: String
    let elapsed: TimeInterval
}

@MainActor
final class LeaveDetailViewModel: ObservableObject {
    let instance: LeaveInstance

    @Published var nodes: [LeaveNode] = []
    @Published var loadingNodes = false
    @Published var nodeError: String?

    @Published var formDetail: JSONValue?
    @Published var loadingForm = false
    @Published var formError: String?

    @Published var lookingUp = false
    @Published var lookupMessage = ""
    @Published var foundTask: TodoTask?

    @Published var completing = false
    @Published var approveResult: TodoApproveResult?

    @Published var verifying = false
    @Published var verifiedStatus: LeaveInstance?

    init(instance: LeaveInstance) {
        self.instance = instance
    }

    var activeNode: LeaveNode? {
        nodes.first(where: { $0.status == 1 && !$0.approvers.isEmpty })
            ?? nodes.first(where: { $0.status == 1 })
            ?? nodes.first
    }

    var approverSummary: String {
        guard let node = activeNode else { return "—" }
        let names = node.approvers.map { $0.name }.filter { !$0.isEmpty }
        return names.isEmpty ? (node.placeholder.isEmpty ? "—" : node.placeholder) : names.joined(separator: "、")
    }

    func loadNodes(token: String) async {
        guard !token.isEmpty else {
            nodeError = "请先设置 token-MAY_ATTENDANCE"
            return
        }
        loadingNodes = true
        nodeError = nil
        do {
            nodes = try await MayAPI.shared.fetchNodeShow(
                flowId: instance.flowId,
                processInstanceId: instance.processInstanceId,
                token: token
            )
        } catch let error as APIError {
            nodeError = error.errorDescription ?? "加载审批节点失败"
        } catch {
            nodeError = error.localizedDescription
        }
        loadingNodes = false
    }

    func loadForm(token: String) async {
        guard !token.isEmpty else {
            formError = "请先设置 token-MAY_ATTENDANCE"
            return
        }
        loadingForm = true
        formError = nil
        do {
            formDetail = try await MayAPI.shared.fetchFormDetail(
                flowId: instance.flowId,
                processInstanceId: instance.processInstanceId,
                token: token
            )
        } catch let error as APIError {
            formError = error.errorDescription ?? "加载表单详情失败"
        } catch {
            formError = error.localizedDescription
        }
        loadingForm = false
    }

    func resetLookup() {
        foundTask = nil
        lookupMessage = ""
        approveResult = nil
        verifiedStatus = nil
    }

    /// 只读：在班主任待办里查找该流程的真实 taskId。
    func lookupTodo(teacherToken: String, teacherName: String) async {
        guard !lookingUp else { return }
        guard instance.status == 1 else {
            lookupMessage = "当前流程状态为「\(instance.statusText)」，无需审批"
            return
        }
        guard !teacherToken.isEmpty else {
            lookupMessage = "所选班主任账号没有可用 token，请重新登录"
            return
        }

        let pid = instance.processInstanceId
        lookingUp = true
        foundTask = nil
        approveResult = nil
        verifiedStatus = nil
        lookupMessage = "正在查询 \(teacherName) 的待办…"
        do {
            let task = try await MayAPI.shared.findTodoTask(processInstanceId: pid, token: teacherToken)
            if let task {
                foundTask = task
                lookupMessage = "已找到待办：节点「\(task.nodeName.isEmpty ? "—" : task.nodeName)」，taskId \(task.taskId)"
                AuditLog.shared.addEvent("待办查询命中：pid=\(pid) taskId=\(task.taskId) 班主任=\(teacherName)")
            } else {
                lookupMessage = "未找到：该流程不在 \(teacherName) 的待办列表中（可能已审批或不在其节点）"
                AuditLog.shared.addEvent("待办查询未命中：pid=\(pid) 班主任=\(teacherName)")
            }
        } catch let error as APIError {
            lookupMessage = error.errorDescription ?? "查询待办失败"
        } catch {
            lookupMessage = error.localizedDescription
        }
        lookingUp = false
    }

    /// 用当前 token 提交 completeTask，并回查流程状态。
    func complete(studentToken: String, approveDesc: String) async {
        guard let task = foundTask, !completing else { return }
        guard !studentToken.isEmpty else {
            approveResult = TodoApproveResult(ok: false, taskId: task.taskId, message: "请先设置 token", elapsed: 0)
            return
        }

        let pid = instance.processInstanceId
        completing = true
        var result: TodoApproveResult?
        let start = Date()
        let outcome = await MayAPI.shared.completeTask(
            processInstanceId: pid,
            taskId: task.taskId,
            approveDesc: approveDesc,
            token: studentToken
        )
        let elapsed = Date().timeIntervalSince(start)

        switch outcome {
        case .hit:
            result = TodoApproveResult(
                ok: true,
                taskId: task.taskId,
                message: "completeTask 成功：taskId \(task.taskId)（节点「\(task.nodeName.isEmpty ? "—" : task.nodeName)」，用时 \(String(format: "%.2f", elapsed))s）",
                elapsed: elapsed
            )
            AuditLog.shared.addEvent("审批完成：pid=\(pid) taskId=\(task.taskId) node=\(task.nodeName) elapsed=\(String(format: "%.2f", elapsed))s")
        case .unauthorized:
            result = TodoApproveResult(ok: false, taskId: task.taskId, message: "Token 失效（401），请重新登录", elapsed: elapsed)
        case .business(let code, let message):
            result = TodoApproveResult(ok: false, taskId: task.taskId, message: "接口返回 \(code)：\(message)", elapsed: elapsed)
        case .network(let message):
            result = TodoApproveResult(ok: false, taskId: task.taskId, message: "网络错误：\(message)", elapsed: elapsed)
        }
        approveResult = result
        completing = false

        if result?.ok == true {
            await verifyAfterApprove(token: studentToken)
        }
    }

    private func verifyAfterApprove(token: String) async {
        verifying = true
        defer { verifying = false }
        do {
            let latest = try await MayAPI.shared.fetchLeaves(token: token, refresh: true)
            if let updated = latest.first(where: { $0.processInstanceId == instance.processInstanceId }) {
                verifiedStatus = updated
            }
        } catch {
            // 校验失败不覆盖提交结果，界面提示手动刷新。
        }
        do {
            nodes = try await MayAPI.shared.fetchNodeShow(
                flowId: instance.flowId,
                processInstanceId: instance.processInstanceId,
                token: token
            )
        } catch {
            // 节点刷新失败时保留原节点列表。
        }
    }
}
