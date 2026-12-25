import Foundation
import Combine

/// 管理后台通用分页列表模型：按数据集定义拼筛选参数、服务端分页、防串页。
@MainActor
final class AdminPagedViewModel: ObservableObject {
    let dataset: AdminDataset

    @Published var rows: [AdminRow] = []
    @Published var page = 1
    @Published var total = 0
    @Published var totalPages = 1
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var fetchedAt: Date?
    @Published var textValues: [String: String] = [:]
    @Published var startDate: Date
    @Published var endDate: Date
    /// 额外固定参数（例如按 userId 查某人的扣分明细）。
    @Published var extraParams: [String: String] = [:]

    private var generation = 0

    init(dataset: AdminDataset) {
        self.dataset = dataset
        let now = Date()
        self.startDate = Calendar.current.startOfDay(for: now.addingTimeInterval(-6 * 86400))
        self.endDate = now
        var values: [String: String] = [:]
        for filter in dataset.filters {
            switch filter.kind {
            case .text:
                values[filter.key] = filter.key == "date" ? MayConfig.todayString() : ""
            case .select:
                values[filter.key] = ""
            case .dateRange:
                break
            }
        }
        self.textValues = values
    }

    var hasFilters: Bool { !dataset.filters.isEmpty }

    /// 当前筛选参数（日期区间按接口格式拼接）。
    func params() -> [String: String] {
        var result: [String: String] = [:]
        for filter in dataset.filters {
            switch filter.kind {
            case .text, .select:
                let value = (textValues[filter.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { result[filter.key] = value }
            case .dateRange:
                let start = MayConfig.dateString(startDate)
                let end = MayConfig.dateString(endDate)
                if filter.usesDateTime {
                    result[filter.startKey] = "\(start) 00:00:00"
                    result[filter.endKey] = "\(end) 23:59:59"
                } else {
                    result[filter.startKey] = start
                    result[filter.endKey] = end
                }
            }
        }
        for (key, value) in extraParams where !value.isEmpty {
            result[key] = value
        }
        return result
    }

    func boot() async {
        guard rows.isEmpty, !loading else { return }
        await load(resetPage: true)
    }

    func refresh() async {
        await load(resetPage: true)
    }

    func load(resetPage: Bool) async {
        let token = AdminSession.shared.token
        guard !token.isEmpty else {
            generation += 1
            loading = false
            rows = []
            errorMessage = "请先登录管理后台"
            return
        }
        if resetPage { page = 1 }
        let targetPage = page
        generation += 1
        let currentGeneration = generation
        loading = true
        errorMessage = nil
        do {
            let result = try await AdminAPI.shared.page(
                dataset: dataset,
                params: params(),
                page: targetPage,
                size: dataset.pageSize,
                token: token
            )
            guard currentGeneration == generation else { return }
            rows = result.records.enumerated().map { AdminRow(json: $0.element, index: $0.offset) }
            total = result.total
            totalPages = max(1, result.pages)
            page = min(max(1, result.current), totalPages)
            fetchedAt = Date()
            loading = false
        } catch let error as APIError {
            guard currentGeneration == generation else { return }
            if case .unauthorized = error {
                rows = []
                errorMessage = "后台登录已过期，请重新登录"
            } else {
                errorMessage = error.errorDescription ?? "加载失败"
            }
            loading = false
        } catch {
            guard currentGeneration == generation else { return }
            errorMessage = error.localizedDescription
            loading = false
        }
    }

    func go(to target: Int) async {
        guard !loading, target >= 1, target <= totalPages, target != page else { return }
        page = target
        await load(resetPage: false)
    }
}

/// 单条详情加载。
@MainActor
final class AdminDetailViewModel: ObservableObject {
    @Published var detail: JSONValue?
    @Published var loading = false
    @Published var errorMessage: String?

    func load(dataset: AdminDataset, id: String) async {
        guard let path = dataset.detailPath else { return }
        let token = AdminSession.shared.token
        guard !token.isEmpty else {
            errorMessage = "请先登录管理后台"
            return
        }
        loading = true
        errorMessage = nil
        do {
            detail = try await AdminAPI.shared.detail(path: path, id: id, token: token)
            loading = false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "加载详情失败"
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}