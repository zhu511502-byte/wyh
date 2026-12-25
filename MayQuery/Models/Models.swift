import Foundation

// MARK: - 学生考勤

struct StudentDayRecord: Identifiable, Hashable, Sendable {
    let studentId: String
    let studentName: String
    let idCard: String
    let administrativeClassId: String
    let administrativeClassName: String
    let teachingClassId: String
    let teachingClassName: String
    let attendanceDate: String
    let totalCount: Int
    let suspendedCount: Int
    let normalCount: Int
    let lateCount: Int
    let totalMinutesLate: Int
    let leaveCount: Int
    let missCount: Int
    let totalHours: Int
    let dayStatus: String
    let dayStatusDesc: String
    let periodNumber: String

    var id: String { studentId.isEmpty ? idCard : studentId }

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let sid = d.str("studentId")
        let idCard = d.str("idCard")
        guard !sid.isEmpty || !idCard.isEmpty else { return nil }
        self.studentId = sid
        self.studentName = d.str("studentName")
        self.idCard = idCard
        self.administrativeClassId = d.str("administrativeClassId")
        self.administrativeClassName = d.str("administrativeClassName")
        self.teachingClassId = d.str("teachingClassId")
        self.teachingClassName = d.str("teachingClassName")
        self.attendanceDate = d.str("attendanceDate")
        self.totalCount = d.int("totalCount")
        self.suspendedCount = d.int("suspendedCount")
        self.normalCount = d.int("normalCount")
        self.lateCount = d.int("lateCount")
        self.totalMinutesLate = d.int("totalMinutesLate")
        self.leaveCount = d.int("leaveCount")
        self.missCount = d.int("missCount")
        self.totalHours = d.int("totalHours")
        self.dayStatus = d.str("dayStatus")
        self.dayStatusDesc = d.str("dayStatusDesc")
        self.periodNumber = d.str("periodNumber")
    }
}

struct StudentFetchResult: Sendable {
    let rows: [StudentDayRecord]
    let fetchedAt: Date
}

struct StudentSummary: Sendable {
    let total: Int
    let normal: Int
    let late: Int
    let leave: Int
    let miss: Int
    let lateMinutes: Int
}

struct StatusOption: Identifiable, Hashable {
    let code: String
    let label: String
    let count: Int
    var id: String { code }
}

struct ClassInfo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let dept: String
    let college: String

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let id = d.str("id")
        guard !id.isEmpty else { return nil }
        self.id = id
        self.name = d.str("name")
        self.dept = d.str("departmentName")
        self.college = d.str("collegeName")
    }
}

struct CourseAttendance: Identifiable, Hashable, Sendable {
    let recordId: String
    let studentId: String
    let idCard: String
    let courseName: String
    let teacherName: String
    let classroomName: String
    let className: String
    let attendanceDate: String
    let checkInTime: String
    let periodNumber: String
    let classHours: Int
    let status: String
    let statusDesc: String
    let minutesLate: Int
    let attendancePicUrl: String
    let index: Int

    var id: String {
        if !recordId.isEmpty { return recordId }
        return "\(studentId)|\(courseName)|\(periodNumber)|\(checkInTime)|\(index)"
    }

    init?(json: JSONValue, index: Int) {
        guard let d = json.objectValue else { return nil }
        self.recordId = d.str("id")
        self.studentId = d.str("studentId")
        self.idCard = d.str("idCard")
        self.courseName = d.str("courseName")
        self.teacherName = d.str("teacherName")
        self.classroomName = d.str("classroomName")
        self.className = d.str("className")
        self.attendanceDate = d.str("attendanceDate")
        self.checkInTime = d.str("checkInTime")
        self.periodNumber = d.str("periodNumber")
        self.classHours = d.int("classHours")
        self.status = d.str("status")
        self.statusDesc = d.str("statusDesc")
        self.minutesLate = d.int("minutesLate")
        self.attendancePicUrl = d.str("attendancePicUrl")
        self.index = index
    }
}

struct DormEvent: Identifiable, Hashable, Sendable {
    let userId: String
    let userName: String
    let certNo: String
    let channelName: String
    let deviceName: String
    let url: String
    let eventTimeStr: String
    let index: Int

    var id: String { "\(index)|\(eventTimeStr)|\(channelName)|\(deviceName)" }

    init?(json: JSONValue, index: Int) {
        guard let d = json.objectValue else { return nil }
        self.userId = d.str("userId")
        self.userName = d.str("userName")
        self.certNo = d.str("certNo")
        self.channelName = d.str("channelName")
        self.deviceName = d.str("deviceName")
        self.url = d.str("url")
        self.eventTimeStr = d.str("eventTimeStr")
        self.index = index
    }
}

struct StudentDetailResult: Sendable {
    let courses: [CourseAttendance]
    let dorm: [DormEvent]
}

// MARK: - 教职工

struct Employee: Identifiable, Hashable, Sendable {
    let name: String
    let idCard: String
    let telephone: String
    let uid: String
    let iid: String
    let parentId: String

    var id: String {
        if !iid.isEmpty { return iid }
        if !uid.isEmpty { return uid }
        return idCard
    }

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        self.name = d.str("name")
        self.idCard = d.str("idCard")
        self.telephone = d.str("telephone")
        self.uid = d.str("uid")
        self.iid = d.str("iid")
        self.parentId = d.str("parentId")
        if name.isEmpty && idCard.isEmpty && uid.isEmpty && iid.isEmpty { return nil }
    }
}

struct EmployeeFetchResult: Sendable {
    let rows: [Employee]
    let fetchedAt: Date
}

// MARK: - 请假审批

/// 班主任待办任务（queryTodoTaskList 返回，含真实 taskId）。
struct TodoTask: Identifiable, Hashable, Sendable {
    let processInstanceId: String
    let taskId: String
    let nodeId: String
    let nodeName: String
    let rootUserName: String
    let processName: String
    let startTime: String

    var id: String { taskId }

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let taskId = d.str("taskId")
        let pid = d.str("processInstanceId")
        guard !taskId.isEmpty, !pid.isEmpty else { return nil }
        let taskName = d.str("taskName")
        let nodeName = d.str("nodeName")
        self.processInstanceId = pid
        self.taskId = taskId
        self.nodeId = d.str("nodeId")
        self.nodeName = nodeName.isEmpty ? taskName : nodeName
        self.rootUserName = d.str("rootUserName")
        self.processName = d.str("processName")
        self.startTime = d.str("startTimeShow").isEmpty ? d.str("startTime") : d.str("startTimeShow")
    }
}

struct LeaveInstance: Identifiable, Hashable, Sendable {
    let processInstanceId: String
    let flowId: String
    let name: String
    let status: Int
    let result: Int?
    let startTimeShow: String
    let endTime: String?
    let reportStatus: String?
    let processType: String?
    let taskAssignShow: String?

    var id: String { processInstanceId }

    var statusText: String {
        switch status {
        case 1: return "审批中"
        case 2: return "已结束"
        case 3: return "已撤回"
        case 4: return "已驳回"
        default: return "状态 \(status)"
        }
    }

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let pid = d.str("processInstanceId")
        guard !pid.isEmpty else { return nil }
        self.processInstanceId = pid
        self.flowId = d.str("flowId")
        self.name = d.str("name")
        self.status = d.int("status")
        self.result = d.optInt("result")
        self.startTimeShow = d.str("startTimeShow")
        self.endTime = d.optStr("endTime")
        self.reportStatus = d.optStr("reportStatus")
        self.processType = d.optStr("processType")
        self.taskAssignShow = d.optStr("taskAssignShow")
    }
}

struct LeaveApprover: Identifiable, Hashable, Sendable {
    let approverId: String
    let name: String
    let status: Int
    let showTimeStr: String
    let operType: String?

    var id: String { approverId.isEmpty ? name : approverId }

    var statusText: String {
        switch status {
        case 0: return "未开始"
        case 1: return "待处理"
        case 2: return "已处理"
        case 3: return "已驳回"
        case 4: return "已通过"
        default: return "状态 \(status)"
        }
    }

    init(json: JSONValue) {
        let d = json.objectValue ?? [:]
        self.approverId = d.str("id")
        self.name = d.str("name")
        self.status = d.int("status")
        self.showTimeStr = d.str("showTimeStr")
        self.operType = d.optStr("operType")
    }
}

struct LeaveComment: Identifiable, Hashable, Sendable {
    let id: String
    let userName: String
    let desc: String
    let descType: String
    let showTimeStr: String

    init(json: JSONValue) {
        let d = json.objectValue ?? [:]
        self.id = UUID().uuidString
        if let user = d["user"]?.objectValue {
            self.userName = user.str("name")
        } else if let userString = d["user"]?.stringValue {
            self.userName = userString
        } else {
            self.userName = d.str("userName")
        }
        self.desc = d.str("desc")
        self.descType = d.str("descType")
        self.showTimeStr = d.str("showTimeStr")
    }
}

struct LeaveNode: Identifiable, Hashable, Sendable {
    let nodeId: String
    let name: String
    let type: Int
    let status: Int
    let placeholder: String
    let approvers: [LeaveApprover]
    let comments: [LeaveComment]

    var id: String { nodeId.isEmpty ? name : nodeId }

    var statusText: String {
        switch status {
        case 0: return "未开始"
        case 1: return "审批中"
        case 2: return "已完成"
        case 3: return "已驳回"
        case 4: return "已通过"
        default: return "状态 \(status)"
        }
    }

    init?(json: JSONValue) {
        guard let d = json.objectValue else { return nil }
        let name = d.str("name")
        let nodeId = d.str("id")
        guard !name.isEmpty || !nodeId.isEmpty else { return nil }
        self.nodeId = nodeId
        self.name = name
        self.type = d.int("type")
        self.status = d.int("status")
        self.placeholder = d.str("placeholder")
        self.approvers = (d["userVoList"]?.arrayValue ?? []).map { LeaveApprover(json: $0) }
        self.comments = (d["approveDescList"]?.arrayValue ?? []).map { LeaveComment(json: $0) }
    }
}
