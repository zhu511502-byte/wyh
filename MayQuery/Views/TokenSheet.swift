import Foundation
import SwiftUI

@MainActor
struct TokenSheet: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @Environment(\.dismiss) private var dismiss

    let onSaved: () -> Void

    @State private var input = ""
    @State private var secure = true

    init(onSaved: @escaping () -> Void) {
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8) {
                        if secure {
                            SecureField("输入 token-MAY_ATTENDANCE", text: $input)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.footnote, design: .monospaced))
                        } else {
                            TextField("输入 token-MAY_ATTENDANCE", text: $input)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.footnote, design: .monospaced))
                        }
                        Button {
                            secure.toggle()
                        } label: {
                            Image(systemName: secure ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(secure ? "显示 token" : "隐藏 token")
                    }

                    Button {
                        tokenStore.save(input)
                        onSaved()
                        dismiss()
                    } label: {
                        Label("保存", systemImage: "checkmark.circle.fill")
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(role: .destructive) {
                        tokenStore.clear()
                        input = ""
                        onSaved()
                    } label: {
                        Label("清除已保存的 Token", systemImage: "trash")
                    }
                } header: {
                    Text("请求头 token-MAY_ATTENDANCE")
                } footer: {
                    Text("自定义 Token 仅保存在本机 UserDefaults（键名 mayToken），不写入日志和导出文件；留空时使用构建时通过 MAY_DEFAULT_TOKEN 注入的内置 Token。")
                }

                Section("当前状态") {
                    LabeledContent("生效来源", value: tokenStore.source)
                    LabeledContent("内置 Token", value: tokenStore.bundledDefaultToken.isEmpty ? "未注入" : "已注入（\(tokenStore.bundledDefaultToken.count) 位）")
                    LabeledContent("当前 Token", value: tokenStore.hasToken ? "已设置" : "未设置")
                }

                Section("说明") {
                    Text("Token 失效（接口返回 401）时，本页会清空列表并提示重新设置。学生端 token 即可访问本应用的全部查询模块。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Token 设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                input = tokenStore.token
            }
        }
    }
}
