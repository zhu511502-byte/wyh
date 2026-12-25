import Foundation
import SwiftUI

/// 数据中心：只保留打卡识别记录、巡课记录、检查报告与别人操行分，另设管理后台与门禁工具入口。
@MainActor
struct DataCenterView: View {
    @EnvironmentObject private var session: AdminSession

    var body: some View {
        NavigationStack {
            List {
                Section("打卡") {
                    NavigationLink {
                        CommuteRecordView()
                    } label: {
                        PreviewRow(
                            title: "打卡识别记录",
                            subtitle: "全量人员打卡记录与抓拍照片",
                            icon: "person.crop.rectangle.stack"
                        ) {
                            EmptyView()
                        }
                    }
                }

                Section("巡课与检查报告") {
                    NavigationLink {
                        ClassInspectionView()
                    } label: {
                        PreviewRow(
                            title: "巡课记录",
                            subtitle: "评分、出勤与巡课照片",
                            icon: "checklist"
                        ) {
                            EmptyView()
                        }
                    }
                    NavigationLink {
                        CheckReportView()
                    } label: {
                        PreviewRow(
                            title: "检查报告",
                            subtitle: "问题、整改照片与责任人",
                            icon: "doc.text.magnifyingglass"
                        ) {
                            EmptyView()
                        }
                    }
                }

                Section("操行分") {
                    NavigationLink {
                        AdminDatasetListView(dataset: AdminRegistry.behaviorScores)
                    } label: {
                        PreviewRow(
                            title: "别人操行分",
                            subtitle: "按姓名或班级查全校操行分与加扣分明细",
                            icon: "star.circle.fill"
                        ) {
                            EmptyView()
                        }
                    }
                }

                Section("管理后台") {
                    NavigationLink {
                        AdminBrowserView()
                    } label: {
                        PreviewRow(
                            title: "后台数据查询",
                            subtitle: "学生档案、门禁记录、考勤、教学、薪资等全校数据",
                            icon: "square.grid.2x2.fill"
                        ) {
                            EmptyView()
                        }
                    }
                    NavigationLink {
                        HikAccessView()
                    } label: {
                        PreviewRow(
                            title: "门禁人员类型",
                            subtitle: "查询门禁人员并修改 userType，改前自动备份",
                            icon: "door.left.hand.open"
                        ) {
                            EmptyView()
                        }
                    }
                }

                Section {
                    if session.hasToken {
                        LabeledContent("后台账号", value: session.displayName)
                    } else {
                        Label("未登录管理后台", systemImage: "person.badge.key")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("数据中心")
        }
    }
}