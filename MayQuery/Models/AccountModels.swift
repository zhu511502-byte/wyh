import Foundation

/// 登录接口返回的 user 对象（字段见规格书 2.2）。
struct LoginUser: Hashable, Sendable {
    let id: String
    let name: String
    let idCard: String
    let telephone: String
    let category: String
    let categoryList: [String]
    let orgCode: String
    let jobLevel: String
    let className: String
    let headTeacherName: String
    let headTeacherPhone: String
    let studentStatus: String

    init(json: JSONValue) {
        let d = json.objectValue ?? [:]
        self.id = d.str("id")
        self.name = d.str("name")
        self.idCard = d.str("idCard")
        self.telephone = d.str("telephone")
        let rawCategory = d.str("category")
        let list = (d["categoryList"]?.arrayValue ?? []).compactMap { $0.stringValue }
        self.categoryList = list
        self.category = rawCategory.isEmpty ? (list.first ?? "") : rawCategory
        self.orgCode = d.str("orgCode")
        self.jobLevel = d.str("jobLevel")
        self.className = d.str("className")
        self.headTeacherName = d.str("headTeacherName")
        self.headTeacherPhone = d.str("headTeacherPhone")
        self.studentStatus = d.str("studentStatus")
    }

    var roleText: String {
        LoginUser.roleText(category: category, categoryList: categoryList, jobLevel: jobLevel)
    }

    static func roleText(category: String, categoryList: [String], jobLevel: String) -> String {
        var parts: [String] = []
        var seen = Set<String>()
        for code in ([category] + categoryList) where !code.isEmpty && seen.insert(code).inserted {
            switch code.uppercased() {
            case "STUDENT": parts.append("学生")
            case "TEACHER": parts.append("教师")
            case "HEAD_TEACHER": parts.append("班主任")
            case "ADMINISTRATIVE": parts.append("行政")
            default: parts.append(code)
            }
        }
        if !jobLevel.isEmpty {
            let level: String
            switch jobLevel {
            case "LEVEL_ONE_DEPUTY": level = "一级副职"
            case "LEVEL_TWO_MAIN": level = "二级正职"
            case "LEVEL_TWO_DEPUTY": level = "二级副职"
            case "LEVEL_THREE_MAIN": level = "三级正职"
            case "LEVEL_THREE_DEPUTY": level = "三级副职"
            case "LEVEL_FOUR_MAIN": level = "四级正职"
            case "LEVEL_FOUR_DEPUTY": level = "四级副职"
            case "LEVEL_FOUR_STAFF": level = "四级职员"
            default: level = jobLevel
            }
            parts.append(level)
        }
        return parts.isEmpty ? "未知角色" : parts.joined(separator: " · ")
    }
}

struct LoginResult: Sendable {
    let token: String
    let user: LoginUser
}

/// 本机保存的账号（token 与用户资料；密码单独存 Keychain，可选）。
struct SavedAccount: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var account: String
    var token: String
    var name: String
    var idCard: String
    var telephone: String
    var category: String
    var categoryList: [String]
    var orgCode: String
    var jobLevel: String
    var className: String
    var headTeacherName: String
    var lastLoginAt: Date
    var tokenUpdatedAt: Date

    var displayName: String { name.isEmpty ? account : name }

    var roleText: String {
        LoginUser.roleText(category: category, categoryList: categoryList, jobLevel: jobLevel)
    }

    var maskedAccount: String {
        let chars = Array(account)
        if chars.count == 18, chars.dropLast().allSatisfy({ $0.isNumber }) {
            return PII.idCard(account)
        }
        return account
    }

    var maskedToken: String {
        guard token.count > 10 else { return token.isEmpty ? "—" : token }
        return String(token.prefix(4)) + "…" + String(token.suffix(4))
    }

    init(id: UUID = UUID(), account: String, token: String, user: LoginUser, now: Date = Date()) {
        self.id = id
        self.account = account
        self.token = token
        self.name = user.name
        self.idCard = user.idCard
        self.telephone = user.telephone
        self.category = user.category
        self.categoryList = user.categoryList
        self.orgCode = user.orgCode
        self.jobLevel = user.jobLevel
        self.className = user.className
        self.headTeacherName = user.headTeacherName
        self.lastLoginAt = now
        self.tokenUpdatedAt = now
    }

    mutating func update(from user: LoginUser, token: String, now: Date = Date()) {
        self.token = token
        self.name = user.name
        self.idCard = user.idCard
        self.telephone = user.telephone
        self.category = user.category
        self.categoryList = user.categoryList
        self.orgCode = user.orgCode
        self.jobLevel = user.jobLevel
        self.className = user.className
        self.headTeacherName = user.headTeacherName
        self.lastLoginAt = now
        self.tokenUpdatedAt = now
    }
}
