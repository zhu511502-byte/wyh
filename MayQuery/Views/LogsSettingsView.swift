import Foundation
import SwiftUI

@MainActor
struct LogsSettingsView: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var log = AuditLog.shared

    @State private var checking = false
    @State private var healthOK: Bool?
    @State private var healthMessage = ""
    @State private var cacheClearedTip = ""
    @State private var showAccounts = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $settings.appearance) {
                        ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label("外观", systemImage: "circle.lefthalf.filled")
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text("显示")
                } footer: {
                    Text("界面会跟随系统的文字大小设置。")
                }

                Section {
                    if let active = tokenStore.activeAccount {
                        LabeledContent("当前账号", value: "\(active.displayName)（\(active.maskedAccount)）")
                        LabeledContent("角色", value: active.roleText)
                    }
                    LabeledContent("Token 来源", value: tokenStore.source)
                    LabeledContent("Token 状态", value: tokenStore.hasToken ? "已设置" : "未设置")
                    Button {
                        showAccounts = true
                    } label: {
                        Label("账号管理与登录", systemImage: "person.2.badge.gearshape.fill")
                    }

                    Button {
                        Task { await runHealthCheck() }
                    } label: {
                        HStack {
                            Label("接口连通性检查", systemImage: "waveform.path.ecg")
                            Spacer()
                            if checking {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(checking)

                    if let healthOK {
                        Label(healthMessage, systemImage: healthOK ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .font(.footnote)
                            .foregroundStyle(healthOK ? .green : .red)
                    }

                    LabeledContent("服务地址", value: MayConfig.baseURLString)
                } header: {
                    Text("账号与 Token")
                }

                Section {
                    Toggle("显示完整身份证 / 手机号", isOn: $settings.showFullPII)
                } header: {
                    Text("数据与脱敏")
                } footer: {
                    Text("关闭时列表与详情默认脱敏（身份证保留前 4 后 4、手机号保留前 3 后 4）；开启后显示完整值。导出文件始终输出完整值。")
                }

                Section {
                    HStack {
                        Text("审批意见")
                        Spacer()
                        TextField("完成审批", text: $settings.approveDesc)
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.done)
                    }
                    LabeledContent("A 层", value: "dm 10–200 · N=46 · 191 个")
                    LabeledContent("B 层", value: "dm 10–200 · N 20–90 · 13,370 个")
                    LabeledContent("C 层", value: "dm 10–250 · subtick 0–255 · 61,696 个")
                } header: {
                    Text("请假审批验证")
                } footer: {
                    Text("B 方案：由 processInstanceId（UUIDv1）预测 taskId，按 A → B → C 三层枚举，共 75,257 个候选，并发 16，命中即停。审批意见默认「完成审批」，可自定义（如「同意」）。")
                }

                Section("缓存与文件") {
                    Button {
                        Task {
                            await MemoryCache.shared.clear()
                            SecureImageLoader.shared.clear()
                            cacheClearedTip = "已清空进程内缓存与图片缓存"
                        }
                    } label: {
                        Label("清空内存缓存", systemImage: "trash.slash")
                    }
                    if !cacheClearedTip.isEmpty {
                        Text(cacheClearedTip)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    LabeledContent("导出目录", value: "文件 App / 我的 iPhone / 五月花查询 / 导出文件")
                    Text("导出文件同时生成在应用 Documents/导出文件/ 下，并通过系统分享面板发送（存储到文件、AirDrop 等）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("操作日志") {
                    NavigationLink {
                        AuditLogView()
                    } label: {
                        Label("查看操作日志（\(log.entries.count) 条）", systemImage: "list.bullet.rectangle.portrait")
                    }
                    Button(role: .destructive) {
                        log.clear()
                    } label: {
                        Label("清空操作日志", systemImage: "trash")
                    }
                    .disabled(log.entries.isEmpty)
                }

                Section {
                    LabeledContent("版本", value: MayConfig.appVersion)
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "com.may.studentquery")
                    LabeledContent("内置 Token", value: tokenStore.bundledDefaultToken.isEmpty ? "未注入" : "已注入")
                    Text("五月花查询台 iOS 版 · 依据《智慧五月花-漏洞详细报告与软件化开发规格》v1.0 实现。默认只读查询；审批验证需二次确认并写入操作日志。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("关于")
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $showAccounts) {
                TokenSheet { }
            }
        }
    }

    private func runHealthCheck() async {
        let token = tokenStore.effectiveToken
        guard !token.isEmpty else {
            healthOK = false
            healthMessage = "请先设置 Token"
            return
        }
        checking = true
        healthOK = nil
        let result = await MayAPI.shared.checkHealth(token: token)
        healthOK = result.ok
        healthMessage = result.message
        checking = false
    }
}

struct AuditLogView: View {
    @ObservedObject private var log = AuditLog.shared

    var body: some View {
        List {
            if log.entries.isEmpty {
                PlaceholderRow(
                    title: "暂无日志",
                    message: "查询、导出与审批验证会记录在这里（已脱敏）。",
                    icon: "doc.text"
                )
            } else {
                ForEach(log.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(entry.method)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.indigo.opacity(0.15)))
                                .foregroundStyle(Color.indigo)
                            Text(entry.path)
                                .font(.system(.caption2, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            if let code = entry.code {
                                Text("\(code)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(code == 200 ? .green : .orange)
                            }
                        }
                        Text(entry.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                        Text("\(MayConfig.timestampString(entry.time)) · \(entry.durationMs)ms")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("操作日志")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("清空") {
                    log.clear()
                }
                .disabled(log.entries.isEmpty)
            }
        }
    }
}
