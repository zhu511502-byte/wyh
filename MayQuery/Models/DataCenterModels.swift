import Foundation

/// 服务端分页结果（数据中心各列表共用）。
struct PagedResult<Item> {
    let items: [Item]
    let total: Int
    let pages: Int
    let current: Int
    let size: Int
}

extension PagedResult: Sendable where Item: Sendable {}

enum DataText {
    /// 去掉富文本里的 HTML 标签与常见实体，保留可读正文。
    static func stripHTML(_ text: String) -> String {
        guard text.contains("<"), text.contains(">") else { return text }
        var result = text
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            result = regex.stringByReplacingMatches(
                in: text,
                options: [],
                range: NSRange(text.startIndex..., in: text),
                withTemplate: ""
            )
        }
        result = result
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 兼容单个 URL、逗号/换行分隔的多个 URL、以及 JSON 字符串数组。
    static func splitImageURLs(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed.hasPrefix("["),
           let data = trimmed.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(JSONValue.self, from: data),
           let array = parsed.arrayValue {
            return array.compactMap { $0.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        var result: [String] = []
        let separators = CharacterSet(charactersIn: ",;\n\r\t ")
        for part in trimmed.components(separatedBy: separators) {
            let url = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.isEmpty { result.append(url) }
        }
        return result
    }

    static func groupedInt(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

// MARK: - WX-09 打卡识别记录

enum CommuteType {
    struct Option: Identifiable, Hashable {
        let code: String
        let label: String
        var id: String { code }
    }

    static let options: [Option] = [
        Option(code: "", label: "全部类型"),
        Option(code: "ON_CLASS", label: "上课考勤"),
        Option(code: "ON_DORMITORY", label: "寝室考勤"),
        Option(code: "IN", label: "入校"),
        Option(code: "OUT", label: "离校"),
        Option(code: "ON_WORK", label: "上班考勤"),
        Option(code: "CANTEEN_DINING", label: "员工食堂用餐"),
        Option(code: "STUDENT_CANTEEN_DINING", label: "团结食堂学生用餐")
    ]

    static func label(_ code: String) -> String {
        switch code {
        case "IN": return "入校"
        case "OUT": return "离校"
        case "ON_CLASS": return "上课考勤"
        case "ON_DORMITORY": return "寝室考勤"
        case "ON_WORK": return "上班考勤"
        case "CANTEEN_DINING": return "员工食堂用餐"
        case "STUDENT_CANTEEN_DINING": return "团结食堂学生用餐"
        default: return code.isEmpty ? "全部类型" : code
        }
    }

    static func symbol(_ code: String) -> String {
        switch code {
        case "IN", "OUT": return "arrow.left.arrow.right.circle.fill"
        case "ON_CLASS": return "book.closed.fill"
        case "ON_DORMITORY": return "bed.double.fill"
        case "ON_WORK": return "briefcase.fill"
        case "CANTEEN_DINING", "STUDENT_CANTEEN_DINING": return "fork.knife"
        default: return "clock.fill"
        }
    }

    static func colorName(_ code: String) -> String {
        switch code {
        case "IN": return "blue"
        case "OUT": return "teal"
        case "ON_CLASS": return "indigo"
        case "ON_DORMITORY": return "purple"
        case "ON_WORK": return "green"
        case "CANTEEN_DINING", "STUDENT_CANTEEN_DINING": return "orange"
        default: return "gray"
        }
    }
}

struct CommuteRecord: Identifiable, Hashable, Sendable {
    let id: String
    let personName: String
    let certNo: String
    let eventTime: String
    let type: String
    let deviceName: String
    let channelName: String
    let url: String
    let createTime: String

    var typeLabel: String { CommuteType.label(type) }
    var hasPhoto: Bool { !url.isEmpty }
}

extension CommuteRecord {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let eventTime = d.str("eventTime")
        let certNo = d.str("certNo")
        let personName = d.str("personName")
        guard !eventTime.isEmpty || !certNo.isEmpty || !personName.isEmpty else { return nil }
        let rawId = d.str("id")
        let fallbackId = "\(eventTime)|\(certNo)|\(d.str("type"))|\(d.str("deviceName"))"
        self.init(
            id: rawId.isEmpty ? fallbackId : rawId,
            personName: personName,
            certNo: certNo,
            eventTime: eventTime,
            type: d.str("type"),
            deviceName: d.str("deviceName"),
            channelName: d.str("channelName"),
            url: d.str("url"),
            createTime: d.str("createTime")
        )
    }
}

// MARK: - WX-10 巡课记录

struct ClassInspectionRecord: Identifiable, Hashable, Sendable {
    let id: String
    let createTime: String
    let reporterName: String
    let teacherName: String
    let teachingClass: String
    let teachingCourse: String
    let teachingSection: String
    let shouldAttend: Int
    let actualAttend: Int
    let leaveCount: Int
    let absentCount: Int
    let sleepCount: Int
    let attendanceRate: Double
    let preClassNorm: String
    let classEtiquette: String
    let teacherNorm: String
    let mandarin: String
    let classDiscipline: String
    let phoneControl: String
    let classroomHygiene: String
    let situation: String
    let deptName: String
    let grade: String
    let photoUrl: String

    var photoURLs: [String] { DataText.splitImageURLs(photoUrl) }

    var scorePairs: [(label: String, value: String)] {
        let pairs: [(String, String)] = [
            ("课前规范", preClassNorm),
            ("课堂礼仪", classEtiquette),
            ("教师规范", teacherNorm),
            ("普通话", mandarin),
            ("课堂纪律", classDiscipline),
            ("手机管控", phoneControl),
            ("教室卫生", classroomHygiene)
        ]
        return pairs.filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { (label: $0.0, value: $0.1) }
    }

    var attendanceRateText: String {
        if attendanceRate <= 0 { return "—" }
        if attendanceRate == attendanceRate.rounded() { return "\(Int(attendanceRate))%" }
        return String(format: "%.2f%%", attendanceRate)
    }
}

extension ClassInspectionRecord {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        let createTime = d.str("createTime")
        let teachingClass = d.str("teachingClass")
        let teachingCourse = d.str("teachingCourse")
        guard !rawId.isEmpty || !teachingClass.isEmpty || !teachingCourse.isEmpty else { return nil }
        let fallbackId = "\(createTime)|\(teachingClass)|\(teachingCourse)|\(d.str("teachingSection"))"
        self.init(
            id: rawId.isEmpty ? fallbackId : rawId,
            createTime: createTime,
            reporterName: d.str("reporterName"),
            teacherName: d.str("teacherName"),
            teachingClass: teachingClass,
            teachingCourse: teachingCourse,
            teachingSection: d.str("teachingSection"),
            shouldAttend: d.int("shouldAttend"),
            actualAttend: d.int("actualAttend"),
            leaveCount: d.int("leaveCount"),
            absentCount: d.int("absentCount"),
            sleepCount: d.int("sleepCount"),
            attendanceRate: d["attendanceRate"]?.doubleValue ?? 0,
            preClassNorm: d.str("preClassNorm"),
            classEtiquette: d.str("classEtiquette"),
            teacherNorm: d.str("teacherNorm"),
            mandarin: d.str("mandarin"),
            classDiscipline: d.str("classDiscipline"),
            phoneControl: d.str("phoneControl"),
            classroomHygiene: d.str("classroomHygiene"),
            situation: d.str("situation"),
            deptName: d.str("deptName"),
            grade: d.str("grade"),
            photoUrl: d.str("photoUrl")
        )
    }
}

// MARK: - WX-10 检查报告

struct CheckReportRecord: Identifiable, Hashable, Sendable {
    let id: String
    let createTime: String
    let category: String
    let location: String
    let question: String
    let photoUrl: String
    let opinions: String
    let processingResponsiblePersonName: String
    let status: String
    let statusName: String
    let processingOptions: String
    let processingPhotoUrl: String
    let createUserName: String

    var photoURLs: [String] { DataText.splitImageURLs(photoUrl) }
    var processingPhotoURLs: [String] { DataText.splitImageURLs(processingPhotoUrl) }
    var statusText: String { statusName.isEmpty ? (status.isEmpty ? "未知状态" : status) : statusName }
}

extension CheckReportRecord {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        let question = d.str("question")
        let location = d.str("location")
        guard !rawId.isEmpty || !question.isEmpty || !location.isEmpty else { return nil }
        let fallbackId = "\(d.str("createTime"))|\(location)|\(question)"
        var options = d.str("processingOptions")
        if options.isEmpty, let raw = d["processingOptions"], !raw.isNull {
            options = raw.stringValue ?? raw.prettyPrinted
        }
        self.init(
            id: rawId.isEmpty ? fallbackId : rawId,
            createTime: d.str("createTime"),
            category: d.str("category"),
            location: location,
            question: question,
            photoUrl: d.str("photoUrl"),
            opinions: d.str("opinions"),
            processingResponsiblePersonName: d.str("processingResponsiblePersonName"),
            status: d.str("status"),
            statusName: d.str("statusName"),
            processingOptions: options,
            processingPhotoUrl: d.str("processingPhotoUrl"),
            createUserName: d.str("createUserName")
        )
    }
}

// MARK: - 文档 11.8 / 11.10 补充数据

struct ProcessGroupItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let showType: String

    var showTypeLabel: String {
        switch showType.lowercased() {
        case "student": return "学生组"
        case "employee": return "员工组"
        default: return showType.isEmpty ? "未分组" : showType
        }
    }
}

extension ProcessGroupItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("groupId")
        guard !rawId.isEmpty || !d.str("name").isEmpty else { return nil }
        self.init(id: rawId, name: d.str("name"), showType: d.str("showType"))
    }
}

struct ProcessFlowItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let flowId: String
    let uniqueId: String
    let processType: String
}

extension ProcessFlowItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let flowId = d.str("flowId")
        let uniqueId = d.str("uniqueId")
        let name = d.str("name")
        guard !flowId.isEmpty || !uniqueId.isEmpty || !name.isEmpty else { return nil }
        let fallbackId = uniqueId.isEmpty ? flowId : uniqueId
        self.init(
            id: fallbackId.isEmpty ? name : fallbackId,
            name: name,
            flowId: flowId,
            uniqueId: uniqueId,
            processType: d.str("processType")
        )
    }
}

struct ProcessFlowSection: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let showTypeLabel: String
    let flows: [ProcessFlowItem]
}

struct BehaviorRuleItem: Identifiable, Hashable, Sendable {
    let id: String
    let category: String
    let score: String
    let behaviorDesc: String
    let sortCode: String
    let status: String

    var categoryLabel: String {
        switch category.uppercased() {
        case "ADD": return "加分"
        case "DEDUCT": return "扣分"
        default: return category
        }
    }
}

extension BehaviorRuleItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let behaviorDesc = d.str("behaviorDesc")
        guard !behaviorDesc.isEmpty || !d.str("id").isEmpty else { return nil }
        let rawId = d.str("id")
        let fallbackId = "\(d.str("category"))|\(behaviorDesc)"
        self.init(
            id: rawId.isEmpty ? fallbackId : rawId,
            category: d.str("category"),
            score: d.str("score"),
            behaviorDesc: behaviorDesc,
            sortCode: d.str("sortCode"),
            status: d.str("status")
        )
    }
}

struct ReportTypeItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let value: String
    let sortCode: String
}

extension ReportTypeItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        guard !rawId.isEmpty || !d.str("name").isEmpty else { return nil }
        self.init(id: rawId, name: d.str("name"), value: d.str("value"), sortCode: d.str("sortCode"))
    }
}

struct CompanyConfigItem: Identifiable, Hashable, Sendable {
    let id: String
    let companyName: String
    let shortName: String
    let businessSector: String
    let address: String
    let businessLineOne: String
    let businessLineTwo: String
}

extension CompanyConfigItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        let companyName = d.str("companyName")
        guard !rawId.isEmpty || !companyName.isEmpty else { return nil }
        self.init(
            id: rawId.isEmpty ? companyName : rawId,
            companyName: companyName,
            shortName: d.str("shortName"),
            businessSector: d.str("businessSector"),
            address: d.str("address"),
            businessLineOne: d.str("businessLineOne"),
            businessLineTwo: d.str("businessLineTwo")
        )
    }
}

struct SubscribeTemplateItem: Identifiable, Hashable, Sendable {
    let bizType: String
    let bizName: String
    let templateId: String
    let pagePath: String
    let remainCount: Int?

    var id: String { templateId.isEmpty ? bizType : templateId }
}

extension SubscribeTemplateItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let templateId = d.str("templateId")
        let bizName = d.str("bizName")
        guard !templateId.isEmpty || !bizName.isEmpty else { return nil }
        self.init(
            bizType: d.str("bizType"),
            bizName: bizName,
            templateId: templateId,
            pagePath: d.str("pagePath"),
            remainCount: d.optInt("remainCount")
        )
    }
}

struct AllClassItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let grade: String
}

extension AllClassItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        let name = d.str("name")
        guard !rawId.isEmpty || !name.isEmpty else { return nil }
        self.init(id: rawId.isEmpty ? name : rawId, name: name, grade: d.str("grade"))
    }
}

struct ClassListEntry: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
}

struct ClassListSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let items: [ClassListEntry]
}

struct TermOptionItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

extension TermOptionItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let rawId = d.str("id")
        guard !rawId.isEmpty || !d.str("name").isEmpty else { return nil }
        self.init(id: rawId, name: d.str("name"))
    }
}

struct TermScoreItem: Hashable, Sendable {
    let behaviorScore: Int
    let termName: String
    let className: String
    let deptName: String
    let instructorName: String
    let majorName: String
}

extension TermScoreItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        guard d["behaviorScore"] != nil || !d.str("termName").isEmpty else { return nil }
        self.init(
            behaviorScore: d.int("behaviorScore"),
            termName: d.str("termName"),
            className: d.str("className"),
            deptName: d.str("deptName"),
            instructorName: d.str("instructorName"),
            majorName: d.str("majorName")
        )
    }
}

struct TermSummary: Identifiable, Hashable, Sendable {
    let id: String
    let termName: String
    let score: TermScoreItem?
    let deductCount: Int
}

struct NoticeItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let department: String
    let content: String
    let attachmentUrl: String
    let publishTime: String
    let statusName: String
    let createUserName: String

    var attachmentURL: URL? {
        let trimmed = attachmentUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("https://") || trimmed.lowercased().hasPrefix("http://") else { return nil }
        return URL(string: trimmed)
    }
}

extension NoticeItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let title = d.str("title")
        guard !title.isEmpty || !d.str("id").isEmpty else { return nil }
        let rawId = d.str("id")
        self.init(
            id: rawId.isEmpty ? title : rawId,
            title: title,
            department: d.str("department"),
            content: DataText.stripHTML(d.str("content")),
            attachmentUrl: d.str("attachmentUrl"),
            publishTime: d.str("publishTime"),
            statusName: d.str("statusName"),
            createUserName: d.str("createUserName")
        )
    }
}

struct RecruitItem: Identifiable, Hashable, Sendable {
    let id: String
    let positionName: String
    let recruitUnit: String
    let salary: String
    let quantity: String
    let contact: String
    let requirements: String
    let attachmentUrl: String
    let statusName: String
    let publishTime: String

    var attachmentURL: URL? {
        let trimmed = attachmentUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("https://") || trimmed.lowercased().hasPrefix("http://") else { return nil }
        return URL(string: trimmed)
    }
}

extension RecruitItem {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let positionName = d.str("positionName")
        guard !positionName.isEmpty || !d.str("id").isEmpty else { return nil }
        let rawId = d.str("id")
        self.init(
            id: rawId.isEmpty ? positionName : rawId,
            positionName: positionName,
            recruitUnit: d.str("recruitUnit"),
            salary: d.str("salary"),
            quantity: d.str("quantity"),
            contact: d.str("contact"),
            requirements: DataText.stripHTML(d.str("requirements")),
            attachmentUrl: d.str("attachmentUrl"),
            statusName: d.str("statusName"),
            publishTime: d.str("publishTime")
        )
    }
}

struct ClassStatsResult: Hashable, Sendable {
    let shouldAttend: Int
    let leaveCount: Int
    let deptName: String
    let grade: String
}

extension ClassStatsResult {
    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        guard d["shouldAttend"] != nil || d["leaveCount"] != nil || !d.str("deptName").isEmpty || !d.str("grade").isEmpty else { return nil }
        self.init(
            shouldAttend: d.int("shouldAttend"),
            leaveCount: d.int("leaveCount"),
            deptName: d.str("deptName"),
            grade: d.str("grade")
        )
    }
}

struct CommuteMonthlyStat: Identifiable, Hashable, Sendable {
    let label: String
    let total: Int
    var id: String { label }
}

enum MonthRangeHelper {
    static func recentMonths(count: Int = 5) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month], from: Date())
        guard var year = components.year, var month = components.month else { return [] }
        var months: [String] = []
        for _ in 0..<max(1, count) {
            months.append(String(format: "%04d-%02d", year, month))
            month -= 1
            if month == 0 {
                month = 12
                year -= 1
            }
        }
        return Array(months.reversed())
    }

    static func monthRange(_ month: String) -> (start: String, end: String)? {
        let parts = month.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let monthNumber = Int(parts[1]),
              (1...12).contains(monthNumber) else { return nil }
        let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
        let days: Int
        switch monthNumber {
        case 1, 3, 5, 7, 8, 10, 12: days = 31
        case 4, 6, 9, 11: days = 30
        default: days = isLeap ? 29 : 28
        }
        let endDay = String(format: "%02d", days)
        return ("\(month)-01 00:00:00", "\(month)-\(endDay) 23:59:59")
    }
}
