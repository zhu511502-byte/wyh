import Foundation
import SwiftUI

@MainActor
struct StudentDetailView: View {
    let row: StudentDayRecord
    let dateString: String
    @ObservedObject var vm: StudentViewModel

    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings

    @State private var detail: StudentDetailResult?
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var previewItem: ImagePreviewItem?

    var body: some View {
        List {
            Section("考勤信息") {
                LabeledContent("行政班", value: row.administrativeClassName.isEmpty ? "—" : row.administrativeClassName)
                if !row.teachingClassName.isEmpty && row.teachingClassName != row.administrativeClassName {
                    LabeledContent("教学班", value: row.teachingClassName)
                }
                LabeledContent("日期", value: row.attendanceDate.isEmpty ? dateString : row.attendanceDate)
                LabeledContent("状态") {
                    StatusText(
                        title: StatusLabels.dayStatusLabel(row.dayStatus, fallback: row.dayStatusDesc),
                        icon: DayStatusColor.icon(for: row.dayStatus),
                        color: DayStatusColor.color(for: row.dayStatus)
                    )
                }
                CopyValueRow(
                    label: "身份证",
                    value: row.idCard,
                    displayValue: settings.showFullPII ? row.idCard : PII.idCard(row.idCard),
                    monospaced: true
                )
                CopyValueRow(label: "studentId", value: row.studentId, displayValue: row.studentId, monospaced: true)
                LabeledContent("节次编号", value: row.periodNumber.isEmpty ? "—" : row.periodNumber)
            }

            Section("节次统计") {
                statRow("应到节次", row.totalCount, "list.number", .indigo)
                statRow("停课节次", row.suspendedCount, "pause.circle", .gray)
                statRow("正常节次", row.normalCount, "checkmark.circle", .green)
                statRow("迟到节次", row.lateCount, "clock", .orange)
                statRow("请假节次", row.leaveCount, "calendar", .indigo)
                statRow("缺卡节次", row.missCount, "exclamationmark.circle", .purple)
                statRow("迟到分钟", row.totalMinutesLate, "timer", .red)
                statRow("总学时", row.totalHours, "hourglass", .teal)
            }

            if loading {
                Section {
                    LoadingRow(text: "加载课程考勤与归寝记录…")
                }
            }

            if let errorMessage {
                Section {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await load(force: true) }
                    })
                }
            }

            if let detail {
                courseSection(detail.courses)
                dormSection(detail.dorm)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(row.studentName.isEmpty ? "学生详情" : row.studentName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load(force: false)
        }
        .refreshable {
            await load(force: true)
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    settings.showFullPII.toggle()
                } label: {
                    Image(systemName: settings.showFullPII ? "eye" : "eye.slash")
                }
                .accessibilityLabel(settings.showFullPII ? "当前显示完整身份证" : "当前脱敏显示身份证")
            }
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }

    private func statRow(_ title: String, _ value: Int, _ icon: String, _ color: Color) -> some View {
        LabeledContent {
            Text("\(value)").monospacedDigit()
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon).foregroundStyle(color)
            }
        }
    }

    private func courseSection(_ courses: [CourseAttendance]) -> some View {
        Section {
            if courses.isEmpty {
                PlaceholderRow(
                    title: "当日无课程考勤记录",
                    message: "接口 student/list 返回空数组。",
                    icon: "book"
                )
            } else {
                ForEach(courses) { course in
                    courseRow(course)
                }
            }
        } header: {
            Text("今日课程考勤 · \(courses.count) 条")
        }
    }

    private func courseRow(_ course: CourseAttendance) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(course.courseName.isEmpty ? "未知课程" : course.courseName)
                    .font(.body.weight(.medium))
                Spacer(minLength: 4)
                StatusText(
                    title: course.statusDesc.isEmpty ? course.status : course.statusDesc,
                    icon: DayStatusColor.courseIcon(for: course.status, desc: course.statusDesc),
                    color: DayStatusColor.courseColor(for: course.status, desc: course.statusDesc)
                )
            }

            HStack(spacing: 12) {
                Label("第 \(course.periodNumber) 节", systemImage: "number")
                if course.classHours > 0 {
                    Label("\(course.classHours) 学时", systemImage: "clock")
                }
                if course.minutesLate > 0 {
                    Label("迟到 \(course.minutesLate) 分", systemImage: "timer")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                if !course.teacherName.isEmpty {
                    Label(course.teacherName, systemImage: "person")
                }
                if !course.classroomName.isEmpty {
                    Label(course.classroomName, systemImage: "mappin.and.ellipse")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if !course.checkInTime.isEmpty {
                Label("打卡时间 \(course.checkInTime)", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !course.attendancePicUrl.isEmpty {
                Button {
                    previewItem = ImagePreviewItem(url: course.attendancePicUrl)
                } label: {
                    HStack(spacing: 8) {
                        SecureImageView(urlString: course.attendancePicUrl)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("打卡照片").font(.footnote.weight(.medium))
                            Text("点击全屏查看").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func dormSection(_ dorm: [DormEvent]) -> some View {
        Section {
            if dorm.isEmpty {
                PlaceholderRow(
                    title: "当日无归寝记录",
                    message: "接口 dormitory/studentDetail 返回空数组。",
                    icon: "moon.zzz"
                )
            } else {
                ForEach(dorm) { event in
                    dormRow(event)
                }
            }
        } header: {
            Text("今日归寝 / 闸机记录 · \(dorm.count) 条")
        }
    }

    private func dormRow(_ event: DormEvent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            PreviewRow(
                title: event.eventTimeStr.isEmpty ? "时间未知" : event.eventTimeStr,
                subtitle: dormSubtitle(event),
                icon: "door.left.hand.open"
            ) {
                EmptyView()
            }
            if !event.url.isEmpty {
                Button {
                    previewItem = ImagePreviewItem(url: event.url)
                } label: {
                    HStack(spacing: 8) {
                        SecureImageView(urlString: event.url)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("现场抓拍").font(.footnote.weight(.medium))
                            Text("点击全屏查看").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
    }

    private func dormSubtitle(_ event: DormEvent) -> String {
        let parts = [event.channelName, event.deviceName].filter { !$0.isEmpty }
        return parts.isEmpty ? "归寝 / 闸机记录" : parts.joined(separator: " · ")
    }

    private func load(force: Bool) async {
        if loading { return }
        if !force, let cached = vm.detailCache["\(dateString)|\(row.studentId)"] ?? vm.detailCache["\(row.attendanceDate)|\(row.studentId)"] {
            detail = cached
            return
        }
        loading = true
        errorMessage = nil
        defer { loading = false }
        if let result = await vm.fetchDetail(for: row, force: force) {
            detail = result
        } else {
            errorMessage = vm.errorMessage ?? "加载详情失败"
        }
    }
}
