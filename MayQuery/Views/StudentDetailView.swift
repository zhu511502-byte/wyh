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
        ScrollView {
            VStack(spacing: 12) {
                profileCard
                summaryGrid

                if loading {
                    LoadingRow(text: "加载课程考勤与归寝记录…")
                }
                if let errorMessage {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await load(force: true) }
                    })
                }
                if let detail {
                    courseSection(detail.courses)
                    dormSection(detail.dorm)
                }
            }
            .padding(12)
        }
        .background(LiquidGlassBackground())
        .navigationTitle(row.studentName.isEmpty ? "学生详情" : row.studentName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load(force: false)
        }
        .refreshable {
            await load(force: true)
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
    }

    private var profileCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(row.studentName.isEmpty ? "未知姓名" : row.studentName)
                        .font(.title3.weight(.bold))
                    StatusBadge(
                        text: StatusLabels.dayStatusLabel(row.dayStatus, fallback: row.dayStatusDesc),
                        color: DayStatusColor.color(for: row.dayStatus)
                    )
                    Spacer()
                }
                InfoRow(label: "身份证", value: settings.showFullPII ? row.idCard : PII.idCard(row.idCard), monospaced: true)
                InfoRow(label: "studentId", value: row.studentId, monospaced: true)
                InfoRow(label: "行政班", value: row.administrativeClassName)
                InfoRow(label: "教学班", value: row.teachingClassName)
                InfoRow(label: "考勤日期", value: row.attendanceDate.isEmpty ? dateString : row.attendanceDate)
                InfoRow(label: "节次编号", value: row.periodNumber)
                InfoRow(label: "总学时", value: "\(row.totalHours)")
            }
        }
    }

    private var summaryGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ],
            spacing: 8
        ) {
            StatCard(title: "应到节次", value: "\(row.totalCount)", icon: "list.number", color: .mayPrimary)
            StatCard(title: "停课节次", value: "\(row.suspendedCount)", icon: "pause.circle.fill", color: .gray)
            StatCard(title: "正常节次", value: "\(row.normalCount)", icon: "checkmark.circle.fill", color: .green)
            StatCard(title: "迟到节次", value: "\(row.lateCount)", icon: "clock.fill", color: .orange)
            StatCard(title: "请假节次", value: "\(row.leaveCount)", icon: "doc.text.fill", color: .blue)
            StatCard(title: "缺卡节次", value: "\(row.missCount)", icon: "xmark.octagon.fill", color: .purple)
            StatCard(title: "迟到分钟", value: "\(row.totalMinutesLate)", icon: "timer", color: .red)
            StatCard(title: "总学时", value: "\(row.totalHours)", icon: "hourglass", color: .teal)
            StatCard(title: "今日归寝", value: detail.map { "\($0.dorm.count) 条" } ?? "—", icon: "door.left.hand.open", color: .indigo)
        }
    }

    private func courseSection(_ courses: [CourseAttendance]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "今日课程考勤", subtitle: "\(courses.count) 条", icon: "book.closed.fill")
            if courses.isEmpty {
                EmptyStateView(title: "当日无课程考勤记录", subtitle: "接口 student/list 返回空数组", icon: "book")
            } else {
                ForEach(courses) { course in
                    CourseAttendanceCard(course: course) {
                        previewItem = ImagePreviewItem(url: course.attendancePicUrl)
                    }
                }
            }
        }
    }

    private func dormSection(_ dorm: [DormEvent]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "今日归寝 / 闸机记录", subtitle: "\(dorm.count) 条", icon: "door.left.hand.open")
            if dorm.isEmpty {
                EmptyStateView(title: "当日无归寝记录", subtitle: "接口 dormitory/studentDetail 返回空数组", icon: "moon.zzz")
            } else {
                ForEach(dorm) { event in
                    DormEventCard(event: event) {
                        previewItem = ImagePreviewItem(url: event.url)
                    }
                }
            }
        }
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

struct InfoRow: View {
    let label: String
    let value: String
    var monospaced = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 68, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CourseAttendanceCard: View {
    let course: CourseAttendance
    let onPreview: () -> Void

    var body: some View {
        CardView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(course.courseName.isEmpty ? "未知课程" : course.courseName)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    StatusBadge(
                        text: course.statusDesc.isEmpty ? course.status : course.statusDesc,
                        color: DayStatusColor.courseColor(for: course.status, desc: course.statusDesc)
                    )
                }

                HStack(spacing: 10) {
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

                HStack(spacing: 10) {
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
                    Button(action: onPreview) {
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
        }
    }
}

struct DormEventCard: View {
    let event: DormEvent
    let onPreview: () -> Void

    var body: some View {
        CardView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.caption)
                        .foregroundStyle(Color.mayPrimary)
                    Text(event.eventTimeStr.isEmpty ? "时间未知" : event.eventTimeStr)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                if !event.channelName.isEmpty {
                    Label(event.channelName, systemImage: "arrow.left.arrow.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !event.deviceName.isEmpty {
                    Label(event.deviceName, systemImage: "sensor.tag.radiowaves.forward")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !event.url.isEmpty {
                    Button(action: onPreview) {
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
        }
    }
}
