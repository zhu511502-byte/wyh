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

struct ProbeResult: Equatable {
    let ok: Bool
    let taskId: String?
    let candidateIndex: Int?
    let elapsed: TimeInterval
    let message: String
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

    @Published var isProbing = false
    @Published var tried = 0
    @Published var totalCandidates = 0
    @Published var probeElapsed: TimeInterval = 0
    @Published var probeNote = ""
    @Published var probeResult: ProbeResult?
    @Published var verifying = false
    @Published var verifiedStatus: LeaveInstance?

    private var probeTask: Task<Void, Never>?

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

    func cancelProbe() {
        probeTask?.cancel()
    }

    func startProbe(token: String, maxMs: Int) {
        guard !isProbing else { return }
        guard instance.status == 1 else {
            probeResult = ProbeResult(ok: false, taskId: nil, candidateIndex: nil, elapsed: 0, message: "当前流程状态为「\(instance.statusText)」，不需要/不能执行审批验证")
            return
        }
        guard let generator = UUIDv1CandidateGenerator(processInstanceId: instance.processInstanceId, maxMs: maxMs) else {
            probeResult = ProbeResult(ok: false, taskId: nil, candidateIndex: nil, elapsed: 0, message: "processInstanceId 不是合法的 UUIDv1，无法推算 taskId")
            return
        }
        guard !token.isEmpty else {
            probeResult = ProbeResult(ok: false, taskId: nil, candidateIndex: nil, elapsed: 0, message: "请先设置 token")
            return
        }

        isProbing = true
        tried = 0
        totalCandidates = generator.total
        probeElapsed = 0
        probeNote = "探测中…"
        probeResult = nil
        verifiedStatus = nil

        let processInstanceId = instance.processInstanceId
        let start = Date()
        probeTask = Task { [weak self] in
            guard let self else { return }
            var next = 0
            var consecutiveNetworkErrors = 0
            var totalNetworkErrors = 0
            var stop = false
            var hitTaskId: String?
            var hitIndex: Int?
            var unauthorized = false
            var lastUIUpdate = Date.distantPast
            let waveSize = 20

            while next < generator.total && !stop && !Task.isCancelled {
                let startIndex = next
                let endIndex = min(startIndex + waveSize, generator.total)
                let results = await withTaskGroup(of: (Int, CompleteProbeOutcome).self) { group -> [(Int, CompleteProbeOutcome)] in
                    for index in startIndex..<endIndex {
                        guard let candidate = generator.candidate(at: index) else { continue }
                        group.addTask {
                            let outcome = await MayAPI.shared.probeCompleteTask(
                                processInstanceId: processInstanceId,
                                taskId: candidate,
                                token: token
                            )
                            return (index, outcome)
                        }
                    }
                    var collected: [(Int, CompleteProbeOutcome)] = []
                    for await item in group {
                        collected.append(item)
                    }
                    return collected.sorted { $0.0 < $1.0 }
                }

                for (index, outcome) in results {
                    switch outcome {
                    case .hit:
                        if hitTaskId == nil {
                            hitTaskId = generator.candidate(at: index)
                            hitIndex = index + 1
                        }
                        stop = true
                    case .unauthorized:
                        unauthorized = true
                        stop = true
                    case .network:
                        consecutiveNetworkErrors += 1
                        totalNetworkErrors += 1
                    case .business(let code, _):
                        consecutiveNetworkErrors = 0
                        if code == 401 {
                            unauthorized = true
                            stop = true
                        }
                    }
                    if stop { break }
                }

                next = endIndex
                self.tried = min(next, generator.total)

                let now = Date()
                let elapsed = now.timeIntervalSince(start)
                if now.timeIntervalSince(lastUIUpdate) > 0.15 || stop {
                    self.probeElapsed = elapsed
                    let rate = elapsed > 0 ? Double(self.tried) / elapsed : 0
                    self.probeNote = String(
                        format: "已尝试 %ld / %ld 个候选 · %.1f 个/秒 · 网络错误 %ld",
                        self.tried, generator.total, rate, totalNetworkErrors
                    )
                    lastUIUpdate = now
                }

                if consecutiveNetworkErrors >= 10 && !stop && !Task.isCancelled {
                    consecutiveNetworkErrors = 0
                    self.probeNote = "连续网络错误 ≥ 10 次，暂停 5 秒后继续…"
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }

            let elapsed = Date().timeIntervalSince(start)
            self.probeElapsed = elapsed
            self.isProbing = false
            self.probeTask = nil

            if Task.isCancelled {
                self.probeResult = ProbeResult(
                    ok: false, taskId: nil, candidateIndex: nil, elapsed: elapsed,
                    message: "已取消探测（已尝试 \(self.tried) 个候选）"
                )
                AuditLog.shared.addEvent("审批验证已取消：pid=\(processInstanceId) tried=\(self.tried)")
                return
            }

            if let taskId = hitTaskId, let index = hitIndex {
                self.probeResult = ProbeResult(
                    ok: true, taskId: taskId, candidateIndex: index, elapsed: elapsed,
                    message: "命中 taskId：\(taskId)（第 \(index) 个候选，用时 \(String(format: "%.2f", elapsed))s）"
                )
                AuditLog.shared.addEvent("审批验证命中：pid=\(processInstanceId) taskId=\(taskId) candidate=\(index) elapsed=\(String(format: "%.2f", elapsed))s")
                await self.verifyAfterProbe(token: token)
            } else if unauthorized {
                self.probeResult = ProbeResult(
                    ok: false, taskId: nil, candidateIndex: nil, elapsed: elapsed,
                    message: "Token 失效（401），已停止探测"
                )
                AuditLog.shared.addEvent("审批验证中止：token 失效 pid=\(processInstanceId) tried=\(self.tried)")
            } else {
                self.probeResult = ProbeResult(
                    ok: false, taskId: nil, candidateIndex: nil, elapsed: elapsed,
                    message: "未命中候选（已尝试 \(self.tried) 个）。目标可能已修复，或 taskId 不可预测；可调大候选窗口后重试"
                )
                AuditLog.shared.addEvent("审批验证未命中：pid=\(processInstanceId) tried=\(self.tried) elapsed=\(String(format: "%.2f", elapsed))s")
            }
        }
    }

    private func verifyAfterProbe(token: String) async {
        verifying = true
        defer { verifying = false }
        do {
            let latest = try await MayAPI.shared.fetchLeaves(token: token, refresh: true)
            if let updated = latest.first(where: { $0.processInstanceId == instance.processInstanceId }) {
                verifiedStatus = updated
            }
        } catch {
            // 校验失败不覆盖已命中的探测结果，界面提示手动刷新。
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
