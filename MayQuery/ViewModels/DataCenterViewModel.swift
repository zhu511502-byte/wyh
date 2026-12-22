import Foundation
import Combine

/// WX-09 打卡识别记录：服务端分页（每页 100 条），支持日期、类型、姓名/证件号筛选。
@MainActor
final class CommuteViewModel: ObservableObject {
    @Published var selectedDate: Date = Date()
    @Published var typeFilter: String = ""
    @Published var keyword: String = ""
    @Published var appliedKeyword: String = ""
    @Published var page: Int = 1
    @Published var rows: [CommuteRecord] = []
    @Published var total: Int = 0
    @Published var totalPages: Int = 1
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var fetchedAt: Date?

    let pageSize = 100
    private var generation = 0

    var dateString: String { MayConfig.dateString(selectedDate) }

    func boot() async {
        guard rows.isEmpty, !loading else { return }
        await load(resetPage: true)
    }

    func search() async {
        appliedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        await load(resetPage: true)
    }

    func clearKeyword() {
        keyword = ""
        appliedKeyword = ""
    }

    func load(resetPage: Bool) async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            generation += 1
            loading = false
            rows = []
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            return
        }
        if resetPage { page = 1 }
        let targetPage = page
        let targetDate = dateString
        let targetType = typeFilter
        let targetKeyword = appliedKeyword
        generation += 1
        let currentGeneration = generation
        loading = true
        errorMessage = nil
        do {
            let result = try await MayAPI.shared.fetchCommuteRecords(
                date: targetDate,
                type: targetType,
                keyword: targetKeyword,
                page: targetPage,
                size: pageSize,
                token: token
            )
            guard currentGeneration == generation else { return }
            rows = result.items
            total = result.total
            totalPages = max(1, result.pages)
            page = min(max(1, result.current), totalPages)
            fetchedAt = Date()
            loading = false
        } catch let error as APIError {
            guard currentGeneration == generation else { return }
            if case .unauthorized = error {
                rows = []
                errorMessage = "Token 失效，请点击右上角钥匙按钮重新设置"
            } else {
                errorMessage = error.errorDescription ?? "加载打卡记录失败"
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

/// 通用服务端分页列表（巡课记录 / 检查报告）。
@MainActor
final class ServerPagedViewModel<Item>: ObservableObject {
    @Published var rows: [Item] = []
    @Published var page: Int = 1
    @Published var total: Int = 0
    @Published var totalPages: Int = 1
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var fetchedAt: Date?

    let pageSize: Int
    private let loader: (String, Int, Int) async throws -> PagedResult<Item>
    private var generation = 0

    init(pageSize: Int = 20, loader: @escaping (String, Int, Int) async throws -> PagedResult<Item>) {
        self.pageSize = pageSize
        self.loader = loader
    }

    func boot() async {
        guard rows.isEmpty, !loading else { return }
        await load(resetPage: true)
    }

    func load(resetPage: Bool) async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            generation += 1
            loading = false
            rows = []
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            return
        }
        if resetPage { page = 1 }
        let targetPage = page
        generation += 1
        let currentGeneration = generation
        loading = true
        errorMessage = nil
        do {
            let result = try await loader(token, targetPage, pageSize)
            guard currentGeneration == generation else { return }
            rows = result.items
            total = result.total
            totalPages = max(1, result.pages)
            page = min(max(1, result.current), totalPages)
            fetchedAt = Date()
            loading = false
        } catch let error as APIError {
            guard currentGeneration == generation else { return }
            if case .unauthorized = error {
                rows = []
                errorMessage = "Token 失效，请点击右上角钥匙按钮重新设置"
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

/// 通用一次性加载列表（元数据类页面）。
@MainActor
final class LoadableViewModel<Item>: ObservableObject {
    @Published var items: [Item] = []
    @Published var loading = false
    @Published var loaded = false
    @Published var errorMessage: String?

    private let loader: (String) async throws -> [Item]

    init(loader: @escaping (String) async throws -> [Item]) {
        self.loader = loader
    }

    func boot() async {
        guard !loaded, !loading else { return }
        await load()
    }

    func load() async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            return
        }
        loading = true
        errorMessage = nil
        do {
            items = try await loader(token)
            loaded = true
            loading = false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "加载失败"
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}

