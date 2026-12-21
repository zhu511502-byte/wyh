import Foundation

enum ExportService {
    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var exportsURL: URL {
        let url = documentsURL.appendingPathComponent("导出文件", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static let studentHeaders: [String] = [
        "序号", "姓名", "身份证号", "studentId", "行政班ID", "行政班", "教学班ID", "教学班",
        "考勤日期", "应到节次", "停课节次", "正常节次", "迟到节次", "迟到总分钟", "请假节次",
        "缺勤节次", "总学时", "日状态码", "日状态", "节次编号", "课程记录数", "课程明细",
        "归寝记录数", "归寝时间", "归寝通道", "归寝设备", "归寝照片", "考勤照片", "导出时间"
    ]

    static let employeeHeaders: [String] = ["序号", "姓名", "身份证号", "手机号", "uid", "iid", "parentId"]

    static func clean(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    static func writeTSV(filename: String, headers: [String], rows: [[String]]) -> URL? {
        var text = "\u{FEFF}" + headers.map(clean).joined(separator: "\t") + "\n"
        for row in rows {
            let padded = row + Array(repeating: "", count: max(0, headers.count - row.count))
            text += padded.prefix(headers.count).map(clean).joined(separator: "\t") + "\n"
        }
        let url = exportsURL.appendingPathComponent(filename)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    /// 学生考勤归寝导出：29 列 TSV，UTF-8 带 BOM。
    /// 第 21–28 列来自已打开过的学生详情缓存，未打开过的学生留空。
    static func exportStudents(
        rows: [StudentDayRecord],
        date: String,
        details: [String: StudentDetailResult]
    ) -> URL? {
        let now = MayConfig.nowString()
        var table: [[String]] = []
        for (index, row) in rows.enumerated() {
            let detail = details["\(date)|\(row.studentId)"] ?? details["\(row.attendanceDate)|\(row.studentId)"]
            let courses = detail?.courses ?? []
            let dorm = detail?.dorm ?? []

            let courseText = courses.map { course in
                var parts = ["\(course.courseName)[\(course.periodNumber)]", course.statusDesc.isEmpty ? course.status : course.statusDesc]
                if course.minutesLate > 0 { parts.append("迟到\(course.minutesLate)分") }
                if !course.teacherName.isEmpty { parts.append("教师:\(course.teacherName)") }
                if !course.classroomName.isEmpty { parts.append("教室:\(course.classroomName)") }
                if !course.checkInTime.isEmpty { parts.append("打卡:\(course.checkInTime)") }
                return parts.joined(separator: " ")
            }.joined(separator: "; ")

            let rowValues: [String] = [
                String(index + 1),
                row.studentName,
                row.idCard,
                row.studentId,
                row.administrativeClassId,
                row.administrativeClassName,
                row.teachingClassId,
                row.teachingClassName,
                row.attendanceDate,
                String(row.totalCount),
                String(row.suspendedCount),
                String(row.normalCount),
                String(row.lateCount),
                String(row.totalMinutesLate),
                String(row.leaveCount),
                String(row.missCount),
                String(row.totalHours),
                row.dayStatus,
                row.dayStatusDesc,
                row.periodNumber,
                detail == nil ? "" : String(courses.count),
                courseText,
                detail == nil ? "" : String(dorm.count),
                dorm.map { $0.eventTimeStr }.joined(separator: ","),
                dorm.map { $0.channelName }.joined(separator: ","),
                dorm.map { $0.deviceName }.joined(separator: ","),
                dorm.map { $0.url }.joined(separator: " , "),
                courses.map { $0.attendancePicUrl }.filter { !$0.isEmpty }.joined(separator: " , "),
                now
            ]
            table.append(rowValues)
        }
        return writeTSV(filename: "学生考勤归寝-\(date).txt", headers: studentHeaders, rows: table)
    }

    /// 教职工导出：7 列 TSV，UTF-8 带 BOM，文件名 教职工信息.txt。
    static func exportEmployees(_ rows: [Employee]) -> URL? {
        var table: [[String]] = []
        for (index, employee) in rows.enumerated() {
            table.append([
                String(index + 1),
                employee.name,
                employee.idCard,
                employee.telephone,
                employee.uid,
                employee.iid,
                employee.parentId
            ])
        }
        return writeTSV(filename: "教职工信息.txt", headers: employeeHeaders, rows: table)
    }

    static func removeAllExports() {
        try? FileManager.default.removeItem(at: exportsURL)
    }
}
