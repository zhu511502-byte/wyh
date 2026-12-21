import Foundation
import Combine

struct NumberedEmployee: Identifiable {
    let index: Int
    let employee: Employee
    var id: String { employee.id }
}

@MainActor
final class EmployeeViewModel: ObservableObject {
    @Published var rows: [Employee] = []
    @Published var keyword: String = "" { didSet { if oldValue != keyword { page = 1 } } }
    @Published var page: Int = 1
    @Published var fetchedAt: Date?
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var exportURL: URL?
    @Published var showShare = false

    let pageSize = 50
    private var loadGeneration = 0

    var filtered: [Employee] {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !kw.isEmpty else { return rows }
        return rows.filter { employee in
            let haystack = [
                employee.name,
                employee.idCard,
                employee.telephone,
                employee.uid,
                employee.iid,
                employee.parentId
            ].joined(separator: "|").lowercased()
            return haystack.contains(kw)
        }
    }

    var totalPages: Int {
        max(1, Int(ceil(Double(filtered.count) / Double(pageSize))))
    }

    var pagedNumbered: [NumberedEmployee] {
        let filteredRows = filtered
        let safePage = min(max(page, 1), totalPages)
        let start = (safePage - 1) * pageSize
        guard start < filteredRows.count else { return [] }
        let slice = filteredRows[start..<min(start + pageSize, filteredRows.count)]
        return slice.enumerated().map { offset, employee in
            NumberedEmployee(index: start + offset + 1, employee: employee)
        }
    }

    func bootstrapIfNeeded() async {
        guard rows.isEmpty, !loading else { return }
        await load(refresh: false)
    }

    func load(refresh: Bool) async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            loadGeneration += 1
            loading = false
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            rows = []
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        loading = true
        errorMessage = nil
        do {
            let result = try await MayAPI.shared.fetchEmployees(token: token, refresh: refresh)
            guard generation == loadGeneration else { return }
            rows = result.rows
            fetchedAt = result.fetchedAt
            page = min(max(page, 1), totalPages)
            loading = false
        } catch let error as APIError {
            guard generation == loadGeneration else { return }
            if case .unauthorized = error {
                errorMessage = "Token 失效，请重新设置"
                rows = []
            } else {
                errorMessage = error.errorDescription ?? "加载教职工失败"
            }
            loading = false
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = error.localizedDescription
            loading = false
        }
    }

    func exportAllFiltered() {
        let target = filtered
        guard !target.isEmpty else {
            errorMessage = "没有可导出的教职工数据"
            return
        }
        if let url = ExportService.exportEmployees(target) {
            exportURL = url
            showShare = true
        } else {
            errorMessage = "导出失败：无法写入导出目录"
        }
    }

    func clear() {
        rows = []
        fetchedAt = nil
        errorMessage = nil
        page = 1
    }
}
