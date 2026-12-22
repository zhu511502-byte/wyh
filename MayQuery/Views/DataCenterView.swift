import Foundation
import SwiftUI

/// 数据中心：对应文档第 11 节新增的数据面（WX-09 / WX-10）与 11.8 / 11.10 补充元数据。
@MainActor
struct DataCenterView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        CommuteRecordView()
                    } label: {
                        PreviewRow(
                            title: "打卡识别记录",
                            subtitle: "全量人员打卡与抓拍照片，按日期、类型、姓名/证件号筛选（含教职工）",
                            icon: "person.crop.rectangle.stack"
                        ) {
                            StatusText(title: "WX-09", icon: "exclamationmark.shield.fill", color: .red)
                        }
                    }
                } header: {
                    Text("WX-09 · 打卡与抓拍")
                } footer: {
                    Text("接口 commuteRecord/myRecordPage：学生 token 可读全量打卡记录与 OSS 抓拍照片；每页 100 条，支持按姓名或 18 位身份证号定位教职工。")
                }

                Section {
                    NavigationLink {
                        ClassInspectionView()
                    } label: {
                        PreviewRow(
                            title: "巡课记录",
                            subtitle: "巡课评分、出勤统计与巡课照片，支持查看详情",
                            icon: "checklist"
                        ) {
                            StatusText(title: "WX-10", icon: "exclamationmark.triangle.fill", color: .orange)
                        }
                    }
                    NavigationLink {
                        CheckReportView()
                    } label: {
                        PreviewRow(
                            title: "检查报告",
                            subtitle: "检查问题、整改照片、责任人及详情",
                            icon: "doc.text.magnifyingglass"
                        ) {
                            StatusText(title: "WX-10", icon: "exclamationmark.triangle.fill", color: .orange)
                        }
                    }
                } header: {
                    Text("WX-10 · 巡课与检查报告")
                } footer: {
                    Text("接口 classInspection/getAllSubmit、classInspection/detail、report/getAllCheckReport、report/getCheckReportById；列表与详情照片均可全屏查看。")
                }

                Section {
                    NavigationLink {
                        ProcessFlowsView()
                    } label: {
                        PreviewRow(
                            title: "流程定义",
                            subtitle: "学生组 3 个流程、员工组 9 个流程（flowId / uniqueId）",
                            icon: "flowchart"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        TermScoreView()
                    } label: {
                        PreviewRow(
                            title: "学期与本人操行分",
                            subtitle: "学期列表、本人操行分与扣分明细数量（只读）",
                            icon: "star.circle"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        BehaviorRulesView()
                    } label: {
                        PreviewRow(
                            title: "操行分规则",
                            subtitle: "加分 / 扣分规则与分值（52 条）",
                            icon: "list.bullet.rectangle"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        ReportTypesView()
                    } label: {
                        PreviewRow(
                            title: "检查报告类型",
                            subtitle: "安全检查、行政检查等类型字典",
                            icon: "square.grid.2x2"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                } header: {
                    Text("补充数据 · 流程与操行分")
                } footer: {
                    Text("操行分修改接口按文档 11.9 / 12 已搁置，本页所有入口均为只读查询。")
                }

                Section {
                    NavigationLink {
                        CompanyConfigsView()
                    } label: {
                        PreviewRow(
                            title: "公司 / 客户配置",
                            subtitle: "公司名称、简称、业务板块与地址",
                            icon: "building.2.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        SubscribeTemplatesView()
                    } label: {
                        PreviewRow(
                            title: "订阅消息模板",
                            subtitle: "模板 ID、业务类型与剩余推送次数",
                            icon: "bell.badge.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        ClassStatsView()
                    } label: {
                        PreviewRow(
                            title: "班级考勤统计",
                            subtitle: "按行政班名称或教学班查询应到人数、请假人数、院系与年级",
                            icon: "chart.bar.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        ClassListsView()
                    } label: {
                        PreviewRow(
                            title: "班级 / 教学班清单",
                            subtitle: "行政班与教学班名称、年级、院系",
                            icon: "graduationcap.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        NoticeListView()
                    } label: {
                        PreviewRow(
                            title: "通知与附件",
                            subtitle: "内部通知正文与 OSS 附件链接",
                            icon: "megaphone.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        RecruitListView()
                    } label: {
                        PreviewRow(
                            title: "招聘记录与附件",
                            subtitle: "招聘岗位、单位、要求与附件",
                            icon: "briefcase.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                    NavigationLink {
                        CommuteMonthlyView()
                    } label: {
                        PreviewRow(
                            title: "打卡月度分布",
                            subtitle: "近 5 个月与全时段打卡记录总数",
                            icon: "chart.bar.fill"
                        ) {
                            StatusText(title: "11.8", icon: "doc.text", color: .indigo)
                        }
                    }
                } header: {
                    Text("补充数据 · 配置与统计")
                } footer: {
                    Text("数据来自文档 2026-12-22 更新的第 11 节；接口均为只读 GET。")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("数据中心")
        }
    }
}
