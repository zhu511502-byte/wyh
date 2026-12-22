import Foundation
import SwiftUI

// MARK: - 11.8 流程定义

@MainActor
struct ProcessFlowsView: View {
    @StateObject private var vm = LoadableViewModel<ProcessFlowSection> { token in
        let groups = try await MayAPI.shared.fetchProcessGroups(token: token)
        var sections: [ProcessFlowSection] = []
        for group in groups {
            let flows = (try? await MayAPI.shared.fetchProcessFlows(groupId: group.id, token: token)) ?? []
            sections.append(ProcessFlowSection(
                id: group.id,
                name: group.name,
                showTypeLabel: group.showTypeLabel,
                flows: flows
            ))
        }
        return sections
    }

    var body: some View {
        List {
            if let errorMessage = vm.errorMessage {
                Section {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await vm.load() }
                    })
                }
            }
            if vm.loading && vm.items.isEmpty {
                Section {
                    LoadingRow(text: "正在加载流程定义…")
                }
            } else if vm.items.isEmpty && vm.errorMessage == nil {
                Section {
                    PlaceholderRow(
                        title: "暂无流程定义",
                        message: "接口 getProcessGroups / getProcessByGroup 返回空数据",
                        icon: "flowchart"
                    )
                }
            }
            ForEach(vm.items) { section in
                Section {
                    if section.flows.isEmpty {
                        Text("该分组暂无流程")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(section.flows) { flow in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(flow.name.isEmpty ? "未命名流程" : flow.name)
                                    .font(.body.weight(.medium))
                                Text("flowId: \(flow.flowId)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                Text("uniqueId: \(flow.uniqueId)")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                if !flow.processType.isEmpty {
                                    Text("processType: \(flow.processType)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("\(section.name.isEmpty ? "未命名分组" : section.name) · \(section.showTypeLabel)（\(section.flows.count) 个流程）")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await vm.load()
        }
        .task {
            await vm.boot()
        }
        .navigationTitle("流程定义")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                RefreshButton(loading: vm.loading) {
                    Task { await vm.load() }
                }
            }
        }
    }
}

// MARK: - 11.8 学期与本人操行分

@MainActor
struct TermScoreView: View {
    @StateObject private var vm = LoadableViewModel<TermSummary> { token in
        let terms = try await MayAPI.shared.fetchTermOptions(token: token)
        guard let term = terms.first else { return [] }
        async let scoreTask = MayAPI.shared.fetchTermScore(term: term.id, token: token)
        async let deductTask = MayAPI.shared.fetchTermDeductCount(term: term.id, token: token)
        let score = try await scoreTask
        let deduct = try await deductTask
        return [TermSummary(id: term.id, termName: term.name, score: score, deductCount: deduct)]
    }

    var body: some View {
        List {
            if let errorMessage = vm.errorMessage {
                Section {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await vm.load() }
                    })
                }
            }
            if vm.loading && vm.items.isEmpty {
                Section {
                    LoadingRow(text: "正在加载学期与操行分…")
                }
            } else if vm.items.isEmpty && vm.errorMessage == nil {
                Section {
                    PlaceholderRow(
                        title: "暂无学期数据",
                        message: "接口 studentBehavior/getTermOptions 返回空数组",
                        icon: "star.circle"
                    )
                }
            }
            if let summary = vm.items.first {
                Section("学期与本人操行分") {
                    LabeledContent("当前学期", value: summary.termName.isEmpty ? "—" : summary.termName)
                    LabeledContent("本人操行分", value: summary.score.map { "\($0.behaviorScore) 分" } ?? "—")
                    LabeledContent("扣分明细", value: "\(summary.deductCount) 条")
                }
                if let score = summary.score {
                    Section("学籍信息") {
                        LabeledContent("班级", value: score.className.isEmpty ? "—" : score.className)
                        LabeledContent("院系", value: score.deptName.isEmpty ? "—" : score.deptName)
                        LabeledContent("专业", value: score.majorName.isEmpty ? "—" : score.majorName)
                        LabeledContent("辅导员", value: score.instructorName.isEmpty ? "—" : score.instructorName)
                    }
                }
                Section {
                    NavigationLink {
                        BehaviorRulesView()
                    } label: {
                        Label("查看操行分规则", systemImage: "list.bullet.rectangle")
                    }
                } footer: {
                    Text("只读查询；操行分修改接口按文档 11.9 / 12 已搁置，不提供写入入口。")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await vm.load()
        }
        .task {
            await vm.boot()
        }
        .navigationTitle("学期与操行分")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                RefreshButton(loading: vm.loading) {
                    Task { await vm.load() }
                }
            }
        }
    }
}

// MARK: - 11.8 操行分规则

@MainActor
struct BehaviorRulesView: View {
    @StateObject private var vm = LoadableViewModel<BehaviorRuleItem> { token in
        try await MayAPI.shared.fetchBehaviorRules(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无操行分规则",
            emptyMessage: "接口 studentBehaviorRule/list 返回空数组",
            emptyIcon: "list.bullet.rectangle",
            headerTitle: "操行分规则"
        ) { rule in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rule.categoryLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(rule.category.uppercased() == "ADD" ? .green : .red)
                    Text(rule.score)
                        .font(.caption.monospacedDigit())
                    Spacer(minLength: 4)
                    if !rule.status.isEmpty {
                        Text(rule.status == "ENABLE" ? "启用" : rule.status)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(rule.behaviorDesc.isEmpty ? "（无描述）" : rule.behaviorDesc)
                    .font(.footnote)
            }
        }
        .navigationTitle("操行分规则")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 检查报告类型

@MainActor
struct ReportTypesView: View {
    @StateObject private var vm = LoadableViewModel<ReportTypeItem> { token in
        try await MayAPI.shared.fetchReportTypes(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无检查报告类型",
            emptyMessage: "接口 type/list 返回空数组",
            emptyIcon: "square.grid.2x2",
            headerTitle: "检查报告类型"
        ) { item in
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name.isEmpty ? "未命名类型" : item.name)
                    .font(.body.weight(.medium))
                Text("value: \(item.value) · id: \(item.id)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("检查报告类型")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 公司 / 客户配置

@MainActor
struct CompanyConfigsView: View {
    @StateObject private var vm = LoadableViewModel<CompanyConfigItem> { token in
        try await MayAPI.shared.fetchCompanyConfigs(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无公司配置",
            emptyMessage: "接口 companyConfig/page 返回空数据",
            emptyIcon: "building.2.fill",
            headerTitle: "公司 / 客户配置"
        ) { item in
            VStack(alignment: .leading, spacing: 3) {
                Text(item.companyName.isEmpty ? "未命名公司" : item.companyName)
                    .font(.body.weight(.medium))
                if !item.shortName.isEmpty {
                    Text("简称：\(item.shortName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !item.businessSector.isEmpty {
                    Text("业务板块：\(item.businessSector)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !item.address.isEmpty {
                    Text(item.address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("公司配置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 订阅消息模板

@MainActor
struct SubscribeTemplatesView: View {
    @StateObject private var vm = LoadableViewModel<SubscribeTemplateItem> { token in
        try await MayAPI.shared.fetchSubscribeTemplates(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无订阅消息模板",
            emptyMessage: "接口 wxMaSubscribe/templateList 返回空数组",
            emptyIcon: "bell.badge.fill",
            headerTitle: "订阅消息模板"
        ) { item in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.bizName.isEmpty ? "未命名模板" : item.bizName)
                        .font(.body.weight(.medium))
                    Spacer(minLength: 4)
                    Text(item.remainCount.map { "剩余 \($0) 次" } ?? "剩余次数未知")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text("bizType: \(item.bizType)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("templateId: \(item.templateId)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if !item.pagePath.isEmpty {
                    Text("pagePath: \(item.pagePath)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("订阅消息模板")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 班级 / 教学班清单

@MainActor
struct ClassListsView: View {
    @StateObject private var vm = LoadableViewModel<ClassListSection> { token in
        let all = try await MayAPI.shared.fetchAllClasses(token: token)
        let selector = try await MayAPI.shared.fetchClasses(token: token, refresh: false)
        let adminSection = ClassListSection(
            id: "admin",
            title: "行政班",
            items: all.map { item in
                ClassListEntry(
                    id: "admin-\(item.id)",
                    title: item.name.isEmpty ? "未命名班级" : item.name,
                    subtitle: item.grade.isEmpty ? "年级未知" : item.grade
                )
            }
        )
        let teachingSection = ClassListSection(
            id: "teaching",
            title: "教学班",
            items: selector.map { item in
                ClassListEntry(
                    id: "teaching-\(item.id)",
                    title: item.name.isEmpty ? "未命名教学班" : item.name,
                    subtitle: [item.dept, item.college].filter { !$0.isEmpty }.joined(separator: " · ")
                )
            }
        )
        return [adminSection, teachingSection]
    }

    var body: some View {
        List {
            if let errorMessage = vm.errorMessage {
                Section {
                    ErrorBanner(message: errorMessage, onRetry: {
                        Task { await vm.load() }
                    })
                }
            }
            if vm.loading && vm.items.isEmpty {
                Section {
                    LoadingRow(text: "正在加载班级清单…")
                }
            } else if vm.items.isEmpty && vm.errorMessage == nil {
                Section {
                    PlaceholderRow(
                        title: "暂无班级数据",
                        message: "接口 class/getAllClass 与 classPageSelector 返回空数据",
                        icon: "graduationcap.fill"
                    )
                }
            }
            ForEach(vm.items) { section in
                Section {
                    if section.items.isEmpty {
                        Text("暂无数据").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(section.items) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.body.weight(.medium))
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("\(section.title) · \(section.items.count) 个")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await vm.load()
        }
        .task {
            await vm.boot()
        }
        .navigationTitle("班级清单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                RefreshButton(loading: vm.loading) {
                    Task { await vm.load() }
                }
            }
        }
    }
}

// MARK: - 11.8 通知与附件

@MainActor
struct NoticeListView: View {
    @StateObject private var vm = LoadableViewModel<NoticeItem> { token in
        try await MayAPI.shared.fetchNotices(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无通知",
            emptyMessage: "接口 notice/getNoticeList 返回空数据",
            emptyIcon: "megaphone.fill",
            headerTitle: "通知"
        ) { item in
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.title.isEmpty ? "未命名通知" : item.title)
                        .font(.body.weight(.medium))
                    Spacer(minLength: 4)
                    if !item.statusName.isEmpty {
                        Text(item.statusName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                if !item.department.isEmpty {
                    Label(item.department, systemImage: "building.2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !item.content.isEmpty {
                    Text(item.content)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }
                if !item.publishTime.isEmpty {
                    Text("发布时间：\(item.publishTime)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let url = item.attachmentURL {
                    Link(destination: url) {
                        Label("打开附件 \(url.lastPathComponent)", systemImage: "paperclip")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
        }
        .navigationTitle("通知与附件")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 招聘记录与附件

@MainActor
struct RecruitListView: View {
    @StateObject private var vm = LoadableViewModel<RecruitItem> { token in
        try await MayAPI.shared.fetchRecruits(token: token)
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无招聘记录",
            emptyMessage: "接口 student/client/recruit/list 返回空数据",
            emptyIcon: "briefcase.fill",
            headerTitle: "招聘记录"
        ) { item in
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.positionName.isEmpty ? "未命名岗位" : item.positionName)
                        .font(.body.weight(.medium))
                    Spacer(minLength: 4)
                    if !item.statusName.isEmpty {
                        Text(item.statusName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                if !item.recruitUnit.isEmpty {
                    Label(item.recruitUnit, systemImage: "building.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    if !item.salary.isEmpty {
                        Label(item.salary, systemImage: "yensign.circle")
                    }
                    if !item.quantity.isEmpty {
                        Label("招 \(item.quantity) 人", systemImage: "person.2")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !item.contact.isEmpty {
                    Label(item.contact, systemImage: "phone")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !item.requirements.isEmpty {
                    Text(item.requirements)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }
                if !item.publishTime.isEmpty {
                    Text("发布时间：\(item.publishTime)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let url = item.attachmentURL {
                    Link(destination: url) {
                        Label("打开附件 \(url.lastPathComponent)", systemImage: "paperclip")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
        }
        .navigationTitle("招聘记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 打卡月度分布

@MainActor
struct CommuteMonthlyView: View {
    @StateObject private var vm = LoadableViewModel<CommuteMonthlyStat> { token in
        let months = MonthRangeHelper.recentMonths(count: 5)
        var stats: [CommuteMonthlyStat] = []
        for month in months {
            guard let range = MonthRangeHelper.monthRange(month) else { continue }
            let total = try await MayAPI.shared.fetchCommuteTotal(
                startTime: range.start,
                endTime: range.end,
                token: token
            )
            stats.append(CommuteMonthlyStat(label: month, total: total))
        }
        let allTime = try await MayAPI.shared.fetchCommuteTotal(token: token)
        stats.insert(CommuteMonthlyStat(label: "全时段", total: allTime), at: 0)
        return stats
    }

    var body: some View {
        MetadataListView(
            vm: vm,
            emptyTitle: "暂无月度统计",
            emptyMessage: "接口 commuteRecord/myRecordPage 返回空数据",
            emptyIcon: "chart.bar.fill",
            headerTitle: "打卡月度分布"
        ) { stat in
            HStack {
                Text(stat.label == "全时段" ? "全时段（全部日期）" : stat.label)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                Spacer()
                Text("\(DataText.groupedInt(stat.total)) 条")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("打卡月度分布")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11.8 班级考勤统计

@MainActor
struct ClassStatsView: View {
    @StateObject private var vm = ClassStatsViewModel()

    var body: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    TextField("行政班名称，如 预科2班", text: $vm.className)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .onSubmit {
                            Task { await vm.queryAdmin() }
                        }
                    Button("查询") {
                        Task { await vm.queryAdmin() }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(vm.adminLoading)
                }
                if vm.adminLoading {
                    LoadingRow(text: "正在查询班级考勤统计…")
                }
                if let error = vm.adminError {
                    ErrorBanner(message: error)
                }
                if let result = vm.adminResult {
                    LabeledContent("应到人数", value: "\(result.shouldAttend)")
                    LabeledContent("请假人数", value: "\(result.leaveCount)")
                    LabeledContent("院系", value: result.deptName.isEmpty ? "—" : result.deptName)
                    LabeledContent("年级", value: result.grade.isEmpty ? "—" : result.grade)
                }
            } header: {
                Text("按行政班名称查询")
            } footer: {
                Text("接口 classInspection/getClassStats?className=，任意班级名称均可查询。")
            }

            Section {
                if vm.loadingClasses {
                    LoadingRow(text: "正在加载教学班清单…")
                } else {
                    Picker("教学班", selection: $vm.selectedClassId) {
                        Text("请选择教学班").tag("")
                        ForEach(vm.classes) { item in
                            Text(item.dept.isEmpty ? item.name : "\(item.name) · \(item.dept)").tag(item.id)
                        }
                    }
                    .pickerStyle(.menu)
                    Button {
                        Task { await vm.queryTeaching() }
                    } label: {
                        HStack {
                            Label("查询教学班统计", systemImage: "chart.bar.fill")
                            Spacer()
                            if vm.teachingLoading {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(vm.teachingLoading || vm.selectedClassId.isEmpty)
                }
                if let error = vm.teachingError {
                    ErrorBanner(message: error)
                }
                if let result = vm.teachingResult {
                    LabeledContent("应到人数", value: "\(result.shouldAttend)")
                    LabeledContent("请假人数", value: "\(result.leaveCount)")
                    LabeledContent("院系", value: result.deptName.isEmpty ? "—" : result.deptName)
                    LabeledContent("年级", value: result.grade.isEmpty ? "—" : result.grade)
                }
            } header: {
                Text("按教学班查询")
            } footer: {
                Text("接口 classInspection/getTeachingClassStats?teachingClassId=；教学班清单来自 classPageSelector。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("班级考勤统计")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await vm.loadClasses()
        }
    }
}
