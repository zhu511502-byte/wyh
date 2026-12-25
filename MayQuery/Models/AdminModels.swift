import Foundation

// MARK: - 管理后台数据模型（依据《管理后台数据接口-查询软件开发文档》与 admin-data-inventory.json）

/// 下拉筛选选项。
struct AdminOption: Hashable {
    let value: String
    let label: String
}

/// 列表筛选项：文本 / 下拉 / 日期区间。
struct AdminFilterSpec: Identifiable, Hashable {
    enum Kind: Hashable {
        case text
        case select
        case dateRange
    }

    let key: String
    let label: String
    let kind: Kind
    let options: [AdminOption]
    let startKey: String
    let endKey: String
    let usesDateTime: Bool

    var id: String {
        if kind == .dateRange { return "\(startKey)-\(endKey)" }
        return key
    }

    static func text(_ key: String, _ label: String) -> AdminFilterSpec {
        AdminFilterSpec(key: key, label: label, kind: .text, options: [], startKey: "", endKey: "", usesDateTime: false)
    }

    static func select(_ key: String, _ label: String, _ options: [(String, String)]) -> AdminFilterSpec {
        AdminFilterSpec(
            key: key,
            label: label,
            kind: .select,
            options: options.map { AdminOption(value: $0.0, label: $0.1) },
            startKey: "",
            endKey: "",
            usesDateTime: false
        )
    }

    static func dateRange(
        _ startKey: String,
        _ endKey: String,
        _ label: String,
        dateTime: Bool = false
    ) -> AdminFilterSpec {
        AdminFilterSpec(
            key: "",
            label: label,
            kind: .dateRange,
            options: [],
            startKey: startKey,
            endKey: endKey,
            usesDateTime: dateTime
        )
    }
}

/// 列表列定义（决定行卡片上显示哪些字段、如何脱敏）。
struct AdminColumnSpec: Hashable {
    enum Kind: Hashable {
        case text
        case pii
        case number
        case photo
        case badge
    }

    let key: String
    let label: String
    let kind: Kind

    static func text(_ key: String, _ label: String) -> AdminColumnSpec {
        AdminColumnSpec(key: key, label: label, kind: .text)
    }

    static func pii(_ key: String, _ label: String) -> AdminColumnSpec {
        AdminColumnSpec(key: key, label: label, kind: .pii)
    }

    static func number(_ key: String, _ label: String) -> AdminColumnSpec {
        AdminColumnSpec(key: key, label: label, kind: .number)
    }

    static func photo(_ key: String, _ label: String) -> AdminColumnSpec {
        AdminColumnSpec(key: key, label: label, kind: .photo)
    }

    static func badge(_ key: String, _ label: String) -> AdminColumnSpec {
        AdminColumnSpec(key: key, label: label, kind: .badge)
    }
}

/// 一个管理后台数据集：路径、筛选、列、详情接口。
struct AdminDataset: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let group: String
    let method: String
    let path: String
    let filters: [AdminFilterSpec]
    let columns: [AdminColumnSpec]
    let detailPath: String?
    let photoKeys: [String]
    let nonPaged: Bool
    let pageSize: Int
}

/// 分页结果（后台统一 current/size + records/total）。
struct AdminPage {
    let records: [JSONValue]
    let total: Int
    let pages: Int
    let current: Int
    let size: Int
}

/// 列表行包装：保留原始 JSON 以便详情/复制。
struct AdminRow: Identifiable, Hashable {
    let id: String
    let index: Int
    let json: JSONValue

    init(json: JSONValue, index: Int) {
        let rawId = json["id"]?.stringValue ?? ""
        var fallback = ""
        let candidateKeys = ["name", "personName", "studentName", "teacherName", "employeeName", "configKey"]
        for key in candidateKeys {
            if let value = json[key]?.stringValue, !value.isEmpty {
                fallback = value
                break
            }
        }
        if fallback.isEmpty {
            fallback = String(index)
        }
        if rawId.isEmpty {
            self.id = String(index) + "#" + fallback
        } else {
            self.id = rawId
        }
        self.index = index
        self.json = json
    }

    var dict: [String: JSONValue] { json.objectValue ?? [:] }

    func text(_ key: String) -> String {
        dict[key]?.stringValue ?? ""
    }

    func int(_ key: String) -> Int? {
        dict[key]?.intValue
    }
}

/// 登录用户（getLoginUser）。
struct AdminUser: Equatable {
    let id: String
    let account: String
    let name: String
    let orgName: String
    let roleNames: [String]

    init(json: JSONValue) {
        let d = json.objectValue ?? [:]
        self.id = d.str("id")
        self.account = d.str("account")
        let name = d.str("name")
        self.name = name.isEmpty ? d.str("nickname") : name
        self.orgName = d.str("orgName")
        self.roleNames = (d["roleNameList"]?.arrayValue ?? []).compactMap { $0.stringValue }
    }

    var roleText: String {
        roleNames.isEmpty ? "管理员" : roleNames.joined(separator: " · ")
    }
}

/// 图形验证码。
struct AdminCaptcha {
    let imageBase64: String
    let reqNo: String
}

// MARK: - 枚举中文名

enum AdminEnum {
    private static let statusMap: [String: String] = [
        "AT_SCHOOL": "在校",
        "PRE_LOSS_OUT": "预示退学",
        "PRE_LOSS_IN": "预示复学",
        "SUSPEND_STUDIES": "休学",
        "LOSS": "退学",
        "LONG_HOLIDAY": "长假",
        "SHORT_HOLIDAY": "短假",
        "WORK_STUDY": "工学交替",
        "SELF_PRACTICE": "自主实习",
        "EXPULSION": "开除",
        "TRIAL": "试读",
        "BOARDING": "住校",
        "DAY_STUDENT": "走读",
        "PENDING_ASSIGNMENT": "待分配",
        "ENABLE": "启用",
        "DISABLED": "停用",
        "NOT_DELETE": "正常",
        "DELETED": "已删除"
    ]

    private static let roleMap: [String: String] = [
        "EMPLOYED": "在职",
        "RESIGNED": "离职",
        "HEAD_TEACHER": "班主任",
        "TEACHER": "教师",
        "FULL_TIME": "全职",
        "ADMINISTRATIVE": "行政",
        "PART_TIME_TEACHER": "兼职教师",
        "WORKER": "工勤",
        "HANGING": "挂编",
        "OUTSOURCE": "外包",
        "LOGISTICS": "后勤",
        "TECH_AND_ADMIN": "技术行政",
        "STUDENT": "学生",
        "FIXED": "固定班次"
    ]

    private static let recordMap: [String: String] = [
        "ON_CLASS": "上课考勤",
        "ON_WORK": "上班考勤",
        "ON_DORMITORY": "寝室考勤",
        "IN": "入校",
        "OUT": "离校",
        "CANTEEN_DINING": "员工食堂",
        "STUDENT_CANTEEN_DINING": "学生食堂",
        "NORMAL": "正常",
        "ABSENT": "缺勤",
        "PENDING": "待定",
        "DATA_ABNORMAL": "数据异常",
        "ON_TIME": "正常",
        "LATE": "迟到",
        "MISS_CARD": "缺卡",
        "MAKE_UP": "补卡",
        "SUSPENDED": "停课"
    ]

    private static let otherMap: [String: String] = [
        "LEAVE_EARLY": "早退",
        "LEAVE": "请假",
        "ABSENTEEISM": "旷工",
        "ABSENT_CARD": "缺卡",
        "REST": "休息",
        "DEDUCT": "扣分",
        "REWARD": "奖励",
        "PASS": "通过",
        "REJECT": "驳回",
        "APPROVED": "已通过",
        "DRAFT": "草稿",
        "CALCULATED": "已计算",
        "CONFIRMED": "已确认",
        "PAID": "已发放",
        "VOID": "作废",
        "DAY": "按日",
        "WEEK": "按周",
        "MONTH": "按月"
    ]

    static func label(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "—" }
        if let value = lookup(trimmed) { return value }
        if let value = lookup(trimmed.uppercased()) { return value }
        return trimmed
    }

    private static func lookup(_ code: String) -> String? {
        if let value = statusMap[code] { return value }
        if let value = roleMap[code] { return value }
        if let value = recordMap[code] { return value }
        return otherMap[code]
    }
}

// MARK: - 数据集注册表

enum AdminRegistry {
    static let groupOrder = ["档案", "门禁与考勤", "学生事务", "教学", "薪资", "基础资料"]

    // MARK: 档案

    static let students = AdminDataset(
        id: "students",
        title: "学生档案",
        icon: "graduationcap.fill",
        group: "档案",
        method: "GET",
        path: "/may/user/student/page",
        filters: [
            .text("name", "姓名"),
            .select("studentStatus", "学籍状态", AdminOptions.studentStatus)
        ],
        columns: [
            .text("name", "姓名"),
            .badge("studentStatus", "学籍"),
            .pii("idCard", "身份证"),
            .text("className", "行政班"),
            .text("deptName", "院系"),
            .text("dormitoryNo", "宿舍"),
            .pii("phone", "手机"),
            .text("wdInstructorName", "班主任")
        ],
        detailPath: "/may/user/student/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let allUsers = AdminDataset(
        id: "allUsers",
        title: "全校用户",
        icon: "person.3.fill",
        group: "档案",
        method: "GET",
        path: "/may/user/page",
        filters: [
            .text("name", "姓名"),
            .select("userType", "用户类型", [("STUDENT", "学生"), ("TEACHER", "教师")])
        ],
        columns: [
            .text("name", "姓名"),
            .badge("userType", "类型"),
            .pii("idCard", "身份证"),
            .text("className", "班级"),
            .text("campusName", "院校"),
            .badge("userStatus", "账号")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let employees = AdminDataset(
        id: "employees",
        title: "教职工",
        icon: "person.2.fill",
        group: "档案",
        method: "GET",
        path: "/may/employee/page",
        filters: [
            .text("name", "姓名"),
            .select("type", "员工类型", AdminOptions.employeeType),
            .select("employmentStatus", "在职状态", [("EMPLOYED", "在职"), ("RESIGNED", "离职")])
        ],
        columns: [
            .text("name", "姓名"),
            .badge("employmentStatus", "在职"),
            .pii("idCard", "身份证"),
            .pii("telephone", "手机"),
            .text("orgName", "组织"),
            .text("post", "岗位"),
            .text("salaryCompanyName", "发薪主体")
        ],
        detailPath: "/may/employee/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let faceDatabase = AdminDataset(
        id: "faceDatabase",
        title: "人脸底库",
        icon: "person.crop.square",
        group: "档案",
        method: "GET",
        path: "/may/facedatabaseimage/page",
        filters: [.text("name", "姓名")],
        columns: [
            .text("name", "姓名"),
            .pii("certificateNumber", "证件号"),
            .photo("url", "证件照"),
            .text("issuePic", "下发"),
            .text("addToPlatform", "平台")
        ],
        detailPath: nil,
        photoKeys: ["url"],
        nonPaged: false,
        pageSize: 20
    )

    // MARK: 门禁与考勤

    static let doorResources = AdminDataset(
        id: "doorResources",
        title: "门禁点位",
        icon: "door.left.hand.open",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facedoorresource/page",
        filters: [
            .text("name", "点位名"),
            .select("type", "点位类型", AdminOptions.doorType)
        ],
        columns: [
            .text("name", "点位"),
            .badge("type", "类型"),
            .text("deviceName", "设备"),
            .text("classroomNoList", "关联教室"),
            .text("groupNameList", "分组"),
            .badge("status", "状态")
        ],
        detailPath: "/may/facedoorresource/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let doorGroups = AdminDataset(
        id: "doorGroups",
        title: "点位分组",
        icon: "rectangle.3.group",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facedoorresource/group/list",
        filters: [],
        columns: [
            .text("name", "分组"),
            .text("remark", "备注"),
            .number("resourceCount", "点位数")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: true,
        pageSize: 100
    )

    static let faceRecords = AdminDataset(
        id: "faceRecords",
        title: "刷脸记录",
        icon: "person.crop.rectangle",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facedevicerecord/page",
        filters: [
            .dateRange("startTime", "endTime", "时间范围", dateTime: true),
            .text("personName", "姓名"),
            .select("type", "类型", AdminOptions.recordType)
        ],
        columns: [
            .text("personName", "姓名"),
            .text("eventTime", "时间"),
            .badge("type", "类型"),
            .text("deviceName", "设备"),
            .text("channelName", "通道"),
            .photo("url", "抓拍")
        ],
        detailPath: nil,
        photoKeys: ["url"],
        nonPaged: false,
        pageSize: 50
    )

    static let inOutRecords = AdminDataset(
        id: "inOutRecords",
        title: "校门进出",
        icon: "arrow.left.arrow.right",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facedevicerecord/inOutRecordPage",
        filters: [
            .dateRange("startTime", "endTime", "时间范围", dateTime: true),
            .text("personName", "姓名")
        ],
        columns: [
            .text("personName", "姓名"),
            .text("eventTime", "时间"),
            .badge("type", "方向"),
            .text("deviceName", "设备"),
            .text("channelName", "通道")
        ],
        detailPath: nil,
        photoKeys: ["url"],
        nonPaged: false,
        pageSize: 50
    )

    static let dormitory = AdminDataset(
        id: "dormitory",
        title: "宿舍考勤",
        icon: "bed.double.fill",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/dormitoryattendance/page",
        filters: [.dateRange("startDate", "endDate", "日期")],
        columns: [
            .text("name", "姓名"),
            .badge("status", "状态"),
            .text("dormitoryNo", "宿舍"),
            .text("className", "班级"),
            .text("lastEventTime", "最近打卡"),
            .photo("url", "抓拍")
        ],
        detailPath: nil,
        photoKeys: ["url"],
        nonPaged: false,
        pageSize: 50
    )

    static let dormitoryStats = AdminDataset(
        id: "dormitoryStats",
        title: "宿舍考勤统计",
        icon: "chart.bar.doc.horizontal",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/dormitoryattendance/statistics/studentPage",
        filters: [.dateRange("startDate", "endDate", "日期")],
        columns: [
            .text("studentName", "姓名"),
            .badge("attendanceStatus", "状态"),
            .text("build", "楼栋"),
            .text("dormitoryNo", "宿舍"),
            .text("className", "班级"),
            .text("firstEventTime", "首次"),
            .text("lastEventTime", "最近"),
            .number("eventCount", "打卡次数")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 50
    )

    static let lessonClassTasks = AdminDataset(
        id: "lessonClassTasks",
        title: "课堂考勤（班级）",
        icon: "list.bullet.rectangle",
        group: "门禁与考勤",
        method: "POST",
        path: "/may/lessonAttendance/classTask/page",
        filters: [.text("date", "日期（YYYY-MM-DD）")],
        columns: [
            .text("courseName", "课程"),
            .text("teacherName", "教师"),
            .text("administrativeClassName", "班级"),
            .text("periodGroup", "节次"),
            .text("locationName", "地点"),
            .text("date", "日期")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let lessonTeacherTasks = AdminDataset(
        id: "lessonTeacherTasks",
        title: "课堂考勤（教师）",
        icon: "person.crop.circle.badge.checkmark",
        group: "门禁与考勤",
        method: "POST",
        path: "/may/lessonAttendance/teacherTask/page",
        filters: [.text("date", "日期（YYYY-MM-DD）")],
        columns: [
            .text("teacherName", "教师"),
            .text("courseName", "课程"),
            .text("date", "日期"),
            .text("periodGroup", "节次")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let dailyTeacher = AdminDataset(
        id: "dailyTeacher",
        title: "教师日考勤",
        icon: "calendar.badge.clock",
        group: "门禁与考勤",
        method: "POST",
        path: "/may/daily/attendance/page",
        filters: [.dateRange("startDate", "endDate", "日期")],
        columns: [
            .text("teacherName", "教师"),
            .text("attendanceDate", "日期"),
            .badge("dayStatus", "状态"),
            .number("lateCount", "迟到"),
            .number("missCardCount", "缺卡"),
            .number("totalMinutesLate", "迟到分钟")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let dailyStudent = AdminDataset(
        id: "dailyStudent",
        title: "学生日考勤",
        icon: "calendar",
        group: "门禁与考勤",
        method: "POST",
        path: "/may/daily/attendance/student/page",
        filters: [.dateRange("startDate", "endDate", "日期")],
        columns: [
            .text("studentName", "学生"),
            .text("administrativeClassName", "行政班"),
            .text("attendanceDate", "日期"),
            .badge("dayStatus", "状态"),
            .number("lateCount", "迟到"),
            .number("leaveCount", "请假"),
            .number("missCount", "缺勤")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 50
    )

    static let commuteShifts = AdminDataset(
        id: "commuteShifts",
        title: "通勤班次",
        icon: "clock.arrow.circlepath",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facecommuteshift/page",
        filters: [.text("name", "班次名")],
        columns: [
            .text("name", "班次"),
            .text("orgName", "组织"),
            .text("startTime", "上班"),
            .text("endTime", "下班"),
            .number("punchCount", "打卡数")
        ],
        detailPath: "/may/facecommuteshift/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let commuteDaily = AdminDataset(
        id: "commuteDaily",
        title: "通勤日汇总",
        icon: "figure.walk",
        group: "门禁与考勤",
        method: "GET",
        path: "/may/facecommutedailysummary/page",
        filters: [
            .dateRange("startDate", "endDate", "日期", dateTime: true),
            .text("name", "姓名")
        ],
        columns: [
            .text("name", "姓名"),
            .text("workDate", "日期"),
            .text("shiftName", "班次"),
            .badge("status", "状态"),
            .number("late", "迟到"),
            .number("absence", "缺勤"),
            .text("orgName", "组织")
        ],
        detailPath: "/may/facecommutedailysummary/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    // MARK: 学生事务

    static let behaviorScores = AdminDataset(
        id: "behaviorScores",
        title: "操行分",
        icon: "star.circle.fill",
        group: "学生事务",
        method: "GET",
        path: "/may/studentbehavior/page",
        filters: [
            .text("name", "姓名"),
            .text("className", "班级")
        ],
        columns: [
            .text("name", "姓名"),
            .number("behaviorScore", "操行分"),
            .text("className", "班级"),
            .text("majorName", "专业"),
            .text("instructorName", "班主任"),
            .text("termName", "学期"),
            .text("deptName", "院系")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let behaviorDeduct = AdminDataset(
        id: "behaviorDeduct",
        title: "扣分明细",
        icon: "minus.circle.fill",
        group: "学生事务",
        method: "GET",
        path: "/may/studentbehaviordeduct/page",
        filters: [
            .text("name", "姓名"),
            .select("type", "类型", [("DEDUCT", "扣分"), ("REWARD", "奖励")])
        ],
        columns: [
            .text("name", "姓名"),
            .badge("type", "类型"),
            .text("reason", "原因"),
            .number("deductPoints", "分值"),
            .text("className", "班级"),
            .text("source", "来源"),
            .text("createTime", "时间"),
            .photo("photoUrl", "照片")
        ],
        detailPath: nil,
        photoKeys: ["photoUrl"],
        nonPaged: false,
        pageSize: 20
    )

    static let scores = AdminDataset(
        id: "scores",
        title: "成绩",
        icon: "chart.line.uptrend.xyaxis",
        group: "学生事务",
        method: "GET",
        path: "/may/studentscore/page",
        filters: [
            .text("name", "姓名"),
            .text("className", "班级")
        ],
        columns: [
            .text("name", "姓名"),
            .text("course", "课程"),
            .text("usualScore", "平时"),
            .text("midtermScore", "期中"),
            .text("endTermScore", "期末"),
            .text("practiceScore", "实践"),
            .text("examStatus", "考核"),
            .text("className", "班级")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let studentAid = AdminDataset(
        id: "studentAid",
        title: "学籍资助",
        icon: "doc.text.fill",
        group: "学生事务",
        method: "GET",
        path: "/may/studentAid/page",
        filters: [],
        columns: [
            .text("name", "姓名"),
            .text("className", "班级"),
            .text("approvalStatus", "审批"),
            .text("familyAnnualIncome", "家庭年收入"),
            .pii("bankCardNo", "银行卡"),
            .text("studentNo", "学号")
        ],
        detailPath: "/may/studentAid/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let statusChange = AdminDataset(
        id: "statusChange",
        title: "学籍异动",
        icon: "arrow.triangle.2.circlepath",
        group: "学生事务",
        method: "GET",
        path: "/may/studentStatusChange/page",
        filters: [.text("className", "班级")],
        columns: [
            .text("studentNames", "学生"),
            .badge("targetStudentStatus", "目标状态"),
            .text("className", "班级"),
            .text("reason", "原因"),
            .badge("status", "审批"),
            .text("reviewTime", "审核时间")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let classInspectionAdmin = AdminDataset(
        id: "classInspectionAdmin",
        title: "班级巡检",
        icon: "checklist",
        group: "学生事务",
        method: "GET",
        path: "/may/classInspection/page",
        filters: [],
        columns: [
            .text("teachingCourse", "课程"),
            .text("teachingClass", "班级"),
            .text("teacherName", "教师"),
            .text("reporterName", "巡检人"),
            .text("situation", "情况"),
            .number("shouldAttend", "应到"),
            .number("actualAttend", "实到"),
            .photo("photoUrl", "照片")
        ],
        detailPath: nil,
        photoKeys: ["photoUrl"],
        nonPaged: false,
        pageSize: 20
    )

    // MARK: 教学

    static let teachingRecords = AdminDataset(
        id: "teachingRecords",
        title: "教学日志",
        icon: "text.book.closed.fill",
        group: "教学",
        method: "GET",
        path: "/may/teachingRecord/page",
        filters: [.dateRange("teachingStartDate", "teachingEndDate", "教学日期")],
        columns: [
            .text("employeeName", "教师"),
            .text("teachingDate", "日期"),
            .text("className", "班级"),
            .text("teachingContent", "教学内容"),
            .badge("reviewStatus", "审核"),
            .number("actualCount", "实到")
        ],
        detailPath: "/may/teachingRecord/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let teachingSchemes = AdminDataset(
        id: "teachingSchemes",
        title: "教案课件",
        icon: "doc.richtext.fill",
        group: "教学",
        method: "GET",
        path: "/may/teachingScheme/page",
        filters: [],
        columns: [
            .text("title", "标题"),
            .text("employeeName", "教师"),
            .text("courseName", "课程"),
            .text("department", "部门"),
            .badge("reviewStatus", "审核"),
            .text("evaluationLevel", "评价")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    // MARK: 薪资

    static let salaryEmployees = AdminDataset(
        id: "salaryEmployees",
        title: "技师薪资档案",
        icon: "yensign.circle.fill",
        group: "薪资",
        method: "GET",
        path: "/may/salaryEmployee/page",
        filters: [],
        columns: [
            .text("employeeName", "姓名"),
            .text("payCompanyName", "发薪主体"),
            .text("salaryStandardAmount", "工资标准"),
            .text("basicSalaryAmount", "基本工资"),
            .text("postAllowanceAmount", "岗位津贴")
        ],
        detailPath: "/may/salaryEmployee/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let salaryBatches = AdminDataset(
        id: "salaryBatches",
        title: "技师薪资批次",
        icon: "calendar.badge.plus",
        group: "薪资",
        method: "GET",
        path: "/may/salaryBatch/page",
        filters: [.text("name", "批次名")],
        columns: [
            .text("name", "批次"),
            .text("payrollMonth", "月"),
            .badge("status", "状态"),
            .number("employeeCount", "人数"),
            .text("netSalaryAmount", "实发合计"),
            .text("grossSalaryAmount", "应发合计")
        ],
        detailPath: "/may/salaryBatch/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let companySalaryEmployees = AdminDataset(
        id: "companySalaryEmployees",
        title: "公司薪资档案",
        icon: "creditcard.fill",
        group: "薪资",
        method: "GET",
        path: "/may/company/salary/employee/page",
        filters: [],
        columns: [
            .text("employeeName", "姓名"),
            .text("payCompanyName", "公司"),
            .text("bankName", "开户行"),
            .pii("bankAccount", "银行卡"),
            .text("salaryStandardAmount", "工资标准")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    static let companySalaryBatches = AdminDataset(
        id: "companySalaryBatches",
        title: "公司薪资批次",
        icon: "rectangle.stack.badge.person.crop",
        group: "薪资",
        method: "GET",
        path: "/may/company/salary/batch/page",
        filters: [.text("name", "批次名")],
        columns: [
            .text("name", "批次"),
            .text("payrollMonth", "月"),
            .badge("status", "状态"),
            .number("employeeCount", "人数")
        ],
        detailPath: "/may/company/salary/batch/detail",
        photoKeys: [],
        nonPaged: false,
        pageSize: 20
    )

    // MARK: 基础资料

    static let departments = AdminDataset(
        id: "departments",
        title: "院系",
        icon: "building.columns.fill",
        group: "基础资料",
        method: "GET",
        path: "/may/department/page",
        filters: [.text("name", "院系名")],
        columns: [
            .text("name", "院系"),
            .text("collegeName", "院校"),
            .text("branchCampusName", "校区"),
            .text("directorName", "负责人"),
            .badge("status", "状态")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let instructors = AdminDataset(
        id: "instructors",
        title: "班主任",
        icon: "person.badge.shield.checkmark",
        group: "基础资料",
        method: "GET",
        path: "/may/instructor/page",
        filters: [.text("name", "姓名")],
        columns: [
            .text("name", "姓名"),
            .text("className", "班级"),
            .text("departmentName", "院系"),
            .pii("telephone", "手机"),
            .text("collegeName", "院校")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let organizations = AdminDataset(
        id: "organizations",
        title: "组织机构",
        icon: "sitemap.fill",
        group: "基础资料",
        method: "GET",
        path: "/may/sys/org/getPage",
        filters: [.text("name", "机构名")],
        columns: [
            .text("name", "机构"),
            .text("categoryName", "类别"),
            .text("code", "编码"),
            .text("directorName", "负责人")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let courses = AdminDataset(
        id: "courses",
        title: "课程",
        icon: "books.vertical.fill",
        group: "基础资料",
        method: "GET",
        path: "/may/course/page",
        filters: [.text("name", "课程名")],
        columns: [
            .text("name", "课程"),
            .text("type", "类型"),
            .text("collegeTermName", "学期")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let mayClasses = AdminDataset(
        id: "mayClasses",
        title: "行政班",
        icon: "person.3.sequence.fill",
        group: "基础资料",
        method: "GET",
        path: "/may/mayClass/page",
        filters: [.text("name", "班级名")],
        columns: [
            .text("name", "班级"),
            .text("grade", "年级"),
            .text("majorName", "专业"),
            .text("instructorName", "班主任"),
            .text("classroomNo", "教室"),
            .badge("status", "状态")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let teachingClasses = AdminDataset(
        id: "teachingClasses",
        title: "教学班",
        icon: "rectangle.3.offgrid.fill",
        group: "基础资料",
        method: "GET",
        path: "/may/teachingClass/page",
        filters: [.text("name", "教学班名")],
        columns: [
            .text("name", "教学班"),
            .text("administrativeClassName", "行政班"),
            .number("studentCount", "人数"),
            .number("weeklyHours", "周课时"),
            .text("instructorName", "教师")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let classrooms = AdminDataset(
        id: "classrooms",
        title: "教室",
        icon: "door.right.hand.open",
        group: "基础资料",
        method: "GET",
        path: "/may/classroom/page",
        filters: [.text("classroomNo", "教室号")],
        columns: [
            .text("classroomNo", "教室"),
            .number("capacity", "容量"),
            .text("allowConcurrent", "可并发")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let dormitories = AdminDataset(
        id: "dormitories",
        title: "宿舍",
        icon: "bed.double",
        group: "基础资料",
        method: "GET",
        path: "/may/dormitory/page",
        filters: [.text("dormitoryNo", "寝室号")],
        columns: [
            .text("build", "楼栋"),
            .text("dormitoryNo", "寝室")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let campuses = AdminDataset(
        id: "campuses",
        title: "校区",
        icon: "mappin.and.ellipse",
        group: "基础资料",
        method: "GET",
        path: "/may/campus/page",
        filters: [.text("name", "校区名")],
        columns: [
            .text("name", "校区"),
            .text("code", "编码"),
            .pii("servicePhone", "电话"),
            .badge("status", "状态")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: false,
        pageSize: 30
    )

    static let dictionary = AdminDataset(
        id: "dictionary",
        title: "数据字典",
        icon: "character.book.closed.fill",
        group: "基础资料",
        method: "GET",
        path: "/dev/dict/tree",
        filters: [],
        columns: [
            .text("name", "字典"),
            .text("dictLabel", "标签"),
            .text("dictValue", "值"),
            .text("category", "分类")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: true,
        pageSize: 300
    )

    static let systemConfig = AdminDataset(
        id: "systemConfig",
        title: "系统配置",
        icon: "gearshape.2.fill",
        group: "基础资料",
        method: "GET",
        path: "/dev/config/sysBaseList",
        filters: [],
        columns: [
            .text("configKey", "配置项"),
            .text("configValue", "值"),
            .text("remark", "备注")
        ],
        detailPath: nil,
        photoKeys: [],
        nonPaged: true,
        pageSize: 100
    )

    static let all: [AdminDataset] = [
        students, allUsers, employees, faceDatabase,
        doorResources, doorGroups, faceRecords, inOutRecords,
        dormitory, dormitoryStats, lessonClassTasks, lessonTeacherTasks,
        dailyTeacher, dailyStudent, commuteShifts, commuteDaily,
        behaviorScores, behaviorDeduct, scores, studentAid, statusChange, classInspectionAdmin,
        teachingRecords, teachingSchemes,
        salaryEmployees, salaryBatches, companySalaryEmployees, companySalaryBatches,
        departments, instructors, organizations, courses, mayClasses, teachingClasses,
        classrooms, dormitories, campuses, dictionary, systemConfig
    ]

    static func datasets(inGroup group: String) -> [AdminDataset] {
        all.filter { $0.group == group }
    }

    static func dataset(id: String) -> AdminDataset? {
        all.first { $0.id == id }
    }
}

enum AdminOptions {
    static let studentStatus: [(String, String)] = [
        ("AT_SCHOOL", "在校"),
        ("PRE_LOSS_OUT", "预示退学"),
        ("PRE_LOSS_IN", "预示复学"),
        ("SUSPEND_STUDIES", "休学"),
        ("LOSS", "退学"),
        ("LONG_HOLIDAY", "长假"),
        ("SHORT_HOLIDAY", "短假"),
        ("WORK_STUDY", "工学交替"),
        ("SELF_PRACTICE", "自主实习"),
        ("EXPULSION", "开除"),
        ("TRIAL", "试读")
    ]

    static let employeeType: [(String, String)] = [
        ("HEAD_TEACHER", "班主任"),
        ("TEACHER", "教师"),
        ("FULL_TIME", "全职"),
        ("ADMINISTRATIVE", "行政"),
        ("PART_TIME_TEACHER", "兼职教师"),
        ("WORKER", "工勤"),
        ("HANGING", "挂编"),
        ("OUTSOURCE", "外包"),
        ("LOGISTICS", "后勤"),
        ("TECH_AND_ADMIN", "技术行政")
    ]

    static let doorType: [(String, String)] = [
        ("ON_CLASS", "上课考勤"),
        ("ON_WORK", "上班考勤"),
        ("ON_DORMITORY", "寝室考勤"),
        ("IN", "入校"),
        ("OUT", "离校"),
        ("CANTEEN_DINING", "员工食堂"),
        ("STUDENT_CANTEEN_DINING", "学生食堂")
    ]

    static let recordType: [(String, String)] = [
        ("ON_CLASS", "上课考勤"),
        ("ON_DORMITORY", "寝室考勤"),
        ("ON_WORK", "上班考勤"),
        ("IN", "入校"),
        ("OUT", "离校")
    ]
}