import Foundation
import Combine

struct NumberedStudent: Identifiable {
    let index: Int
    let row: StudentDayRecord
    var id: String { row.id }
}

@MainActor
final class StudentViewModel: ObservableObject {
    @Published var rows: [StudentDayRecord] = []
    @Published var classes: [ClassInfo] = []
    @Published var selectedDate: Date = Date() {
        didSet { if !Calendar.current.isDate(oldValue, inSameDayAs: selectedDate) { page = 1 } }
    }
    @Published var classId: String = "" { didSet { if oldValue != classId { page = 1 } } }
    @Published var statusFilter: String = "" { didSet { if oldValue != statusFilter { page = 1 } } }
    @Published var keyword: String = "" { didSet { if oldValue != keyword { page = 1 } } }
    @Published var page: Int = 1
    @Published var fetchedAt: Date?
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var detailCache: [String: StudentDetailResult] = [:]
    @Published var exportURL: URL?
    @Published var showShare = false
    @Published var exporting = false

    let pageSize = 50
    private var loadedDate = ""
    private var loadGeneration = 0

    var dateString: String { MayConfig.dateString(selectedDate) }

    /// 当天列表为空时的提示：服务端按考勤记录生成当日汇总，生成完成前查询当天会返回 0 条。
    var emptyHint: String {
        if Calendar.current.isDateInToday(selectedDate) {
            return "今日考勤汇总由服务端按考勤记录生成，上午可能尚未生成（0 条）；生成后下拉刷新即可，通常中午前后出现数据"
        }
        return "点击右上角刷新按钮拉取当日数据"
    }

    var filteredRows: [StudentDayRecord] {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return rows.filter { row in
            if !classId.isEmpty && row.administrativeClassId != classId && row.teachingClassId != classId {
                return false
            }
            if !statusFilter.isEmpty && row.dayStatus != statusFilter {
                return false
            }
            if !kw.isEmpty {
                let haystack = [
                    row.studentName,
                    row.idCard,
                    row.studentId,
                    row.administrativeClassName,
                    row.teachingClassName
                ].joined(separator: "|").lowercased()
                if !haystack.contains(kw) { return false }
            }
            return true
        }
    }

    var totalPages: Int {
        max(1, Int(ceil(Double(filteredRows.count) / Double(pageSize))))
    }

    var pagedNumbered: [NumberedStudent] {
        let filtered = filteredRows
        let safePage = min(max(page, 1), totalPages)
        let start = (safePage - 1) * pageSize
        guard start < filtered.count else { return [] }
        let slice = filtered[start..<min(start + pageSize, filtered.count)]
        return slice.enumerated().map { offset, row in
            NumberedStudent(index: start + offset + 1, row: row)
        }
    }

    var statusOptions: [StatusOption] {
        var counts: [String: Int] = [:]
        var labels: [String: String] = [:]
        for row in rows {
            counts[row.dayStatus, default: 0] += 1
            if labels[row.dayStatus] == nil {
                labels[row.dayStatus] = StatusLabels.dayStatusLabel(row.dayStatus, fallback: row.dayStatusDesc)
            }
        }
        return counts.keys.sorted().map { code in
            StatusOption(code: code, label: labels[code] ?? code, count: counts[code] ?? 0)
        }
    }

    var summary: StudentSummary {
        let filtered = filteredRows
        return StudentSummary(
            total: filtered.count,
            normal: filtered.reduce(0) { $0 + $1.normalCount },
            late: filtered.reduce(0) { $0 + $1.lateCount },
            leave: filtered.reduce(0) { $0 + $1.leaveCount },
            miss: filtered.reduce(0) { $0 + $1.missCount },
            lateMinutes: filtered.reduce(0) { $0 + $1.totalMinutesLate }
        )
    }

    func boot() async {
        guard !loading else { return }
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            errorMessage = "请先设置 token-MAY_ATTENDANCE（右上角钥匙按钮）"
            return
        }
        await load(refresh: false)
    }

    func load(refresh: Bool) async {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            loadGeneration += 1
            loading = false
            errorMessage = "请先设置 token-MAY_ATTENDANCE（右上角钥匙按钮）"
            rows = []
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        let targetDate = dateString
        loading = true
        errorMessage = nil
        do {
            let result = try await MayAPI.shared.fetchStudents(date: targetDate, token: token, refresh: refresh)
            guard generation == loadGeneration, targetDate == dateString else { return }
            rows = result.rows
            fetchedAt = result.fetchedAt
            loadedDate = targetDate
            page = 1
            if classes.isEmpty {
                let loadedClasses = (try? await MayAPI.shared.fetchClasses(token: token, refresh: false)) ?? []
                guard generation == loadGeneration else { return }
                classes = loadedClasses
            }
            loading = false
        } catch let error as APIError {
            guard generation == loadGeneration else { return }
            if case .unauthorized = error {
                errorMessage = "Token 失效，请点击右上角钥匙按钮重新设置"
                rows = []
            } else {
                errorMessage = error.errorDescription ?? "加载失败"
            }
            loading = false
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = error.localizedDescription
            loading = false
        }
    }

    func fetchDetail(for row: StudentDayRecord, force: Bool = false) async -> StudentDetailResult? {
        let token = TokenStore.shared.effectiveToken
        guard !token.isEmpty else {
            errorMessage = "请先设置 token-MAY_ATTENDANCE"
            return nil
        }
        let key = "\(dateString)|\(row.studentId)"
        if !force, let cached = detailCache[key] {
            return cached
        }
        let date = row.attendanceDate.isEmpty ? dateString : row.attendanceDate
        do {
            let result = try await MayAPI.shared.fetchStudentDetail(date: date, studentId: row.studentId, token: token, refresh: force)
            detailCache[key] = result
            detailCache["\(date)|\(row.studentId)"] = result
            return result
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "加载详情失败"
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func exportFiltered() {
        let filtered = filteredRows
        guard !filtered.isEmpty else {
            errorMessage = "没有可导出的学生数据"
            return
        }
        exporting = true
        defer { exporting = false }
        if let url = ExportService.exportStudents(rows: filtered, date: loadedDate.isEmpty ? dateString : loadedDate, details: detailCache) {
            exportURL = url
            showShare = true
        } else {
            errorMessage = "导出失败：无法写入导出目录"
        }
    }

    func clear() {
        rows = []
        classes = []
        fetchedAt = nil
        detailCache = [:]
        errorMessage = nil
        page = 1
    }
}
