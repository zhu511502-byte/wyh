import Foundation
import SwiftUI

@MainActor
struct TokenSheet: View {
    @EnvironmentObject private var tokenStore: TokenStore
    @Environment(\.dismiss) private var dismiss

    let onSaved: () -> Void

    @State private var input = ""
    @State private var secure = true
    @State private var showLogin = false
    @State private var loginPrefillAccount = ""
    @State private var loginPrefillPassword = ""
    @State private var loginRemember = true
    @State private var showDeleteConfirm = false
    @State private var pendingDelete: SavedAccount?

    init(onSaved: @escaping () -> Void) {
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    currentSection
                } header: {
                    Text("当前账号")
                }

                Section {
                    if tokenStore.accounts.isEmpty {
                        PlaceholderRow(
                            title: "还没有保存的账号",
                            message: "登录小程序账号后自动保存 token 与用户资料。",
                            icon: "person.badge.plus"
                        )
                    } else {
                        ForEach(tokenStore.accounts) { account in
                            accountRow(account)
                        }
                    }
                    Button {
                        openLogin(prefill: nil)
                    } label: {
                        Label("登录小程序账号", systemImage: "person.badge.key.fill")
                    }
                } header: {
                    Text("账号管理 · \(tokenStore.accounts.count) 个")
                } footer: {
                    Text("点击「切换」更换当前账号；当前账号可点刷新图标重新登录；左滑删除账号并清除其保存的密码。")
                }

                Section {
                    HStack(spacing: 8) {
                        if secure {
                            SecureField("token-MAY_ATTENDANCE", text: $input)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.footnote, design: .monospaced))
                        } else {
                            TextField("token-MAY_ATTENDANCE", text: $input)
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
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(secure ? "显示 token" : "隐藏 token")
                    }

                    Button {
                        tokenStore.save(input)
                        input = ""
                        onSaved()
                        dismiss()
                    } label: {
                        Label("保存手动 Token", systemImage: "checkmark.circle.fill")
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(role: .destructive) {
                        tokenStore.clear()
                        input = ""
                        onSaved()
                    } label: {
                        Label("清除当前 Token", systemImage: "trash")
                    }
                } header: {
                    Text("手动 Token")
                } footer: {
                    Text("直接粘贴 token-MAY_ATTENDANCE。保存后退出账号激活状态，改为手动 Token 模式。")
                }

                Section {
                    Text("登录接口：POST /auth/may/attendance/login，参数 account + SM2 加密后的密码（C1C3C2，本地 C 实现，公钥内置）。成功后自动保存 token 与用户资料；开启「记住密码」时密码存入系统 Keychain，删除账号时一并清除。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("登录说明")
                } footer: {
                    Text("内置 Token：\(tokenStore.bundledDefaultToken.isEmpty ? "未注入" : "已注入")")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("账号与 Token")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        openLogin(prefill: nil)
                    } label: {
                        Label("登录", systemImage: "person.badge.key.fill")
                    }
                }
            }
            .sheet(isPresented: $showLogin) {
                LoginView(
                    prefillAccount: loginPrefillAccount,
                    prefillPassword: loginPrefillPassword,
                    rememberPassword: loginRemember
                ) { _ in
                    onSaved()
                }
            }
            .alert("删除账号？", isPresented: $showDeleteConfirm, presenting: pendingDelete) { account in
                Button("取消", role: .cancel) {
                    pendingDelete = nil
                }
                Button("删除", role: .destructive) {
                    delete(account)
                }
            } message: { account in
                Text("将删除账号 \(account.displayName)（\(account.maskedAccount)）及其保存的 token 与密码。")
            }
        }
    }

    @ViewBuilder
    private var currentSection: some View {
        if let active = tokenStore.activeAccount {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(active.displayName)
                        .font(.headline)
                    Text(tokenStore.source)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                StatusText(
                    title: tokenStore.hasToken ? "可用" : "缺失",
                    icon: tokenStore.hasToken ? "checkmark.circle" : "exclamationmark.circle",
                    color: tokenStore.hasToken ? .green : .orange
                )
            }
            .padding(.vertical, 2)

            LabeledContent("账号", value: active.maskedAccount)
            LabeledContent("角色", value: active.roleText)
            if !active.className.isEmpty {
                LabeledContent("班级", value: active.className)
            }
            if !active.idCard.isEmpty {
                LabeledContent("身份证", value: PII.idCard(active.idCard))
            }
            LabeledContent("Token", value: active.maskedToken)
            LabeledContent("登录时间", value: MayConfig.timestampString(active.lastLoginAt))
        } else {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tokenStore.hasToken ? "Token 已设置" : "尚未设置 Token")
                        .font(.headline)
                    Text(tokenStore.source)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                StatusText(
                    title: tokenStore.hasToken ? "可用" : "缺失",
                    icon: tokenStore.hasToken ? "checkmark.circle" : "exclamationmark.circle",
                    color: tokenStore.hasToken ? .green : .orange
                )
            }
            .padding(.vertical, 2)

            if tokenStore.hasToken {
                Text("当前为手动 Token 或构建期内置 Token。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("登录小程序账号获取 token，或在下方手动粘贴 token-MAY_ATTENDANCE。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func accountRow(_ account: SavedAccount) -> some View {
        let isActive = tokenStore.activeAccountId == account.id
        return HStack(spacing: 12) {
            Image(systemName: "person.crop.circle")
                .font(.title3)
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.displayName)
                        .font(.body.weight(.medium))
                    if isActive {
                        Text("当前")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                }
                Text("\(account.maskedAccount) · \(account.roleText)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("Token \(account.maskedToken) · \(MayConfig.timestampString(account.lastLoginAt))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isActive {
                Button {
                    openLogin(prefill: account)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("重新登录 \(account.displayName)")
            } else {
                Button("切换") {
                    tokenStore.switchTo(account)
                    onSaved()
                    dismiss()
                }
                .buttonStyle(.borderless)
                .font(.footnote.weight(.semibold))
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = account
                showDeleteConfirm = true
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func openLogin(prefill: SavedAccount?) {
        if let prefill {
            loginPrefillAccount = prefill.account
            let savedPassword = tokenStore.password(for: prefill.account)
            loginPrefillPassword = savedPassword ?? ""
            loginRemember = savedPassword != nil
        } else {
            loginPrefillAccount = ""
            loginPrefillPassword = ""
            loginRemember = true
        }
        showLogin = true
    }

    private func delete(_ account: SavedAccount) {
        let wasActive = tokenStore.activeAccountId == account.id
        tokenStore.remove(account)
        pendingDelete = nil
        if wasActive {
            onSaved()
        }
    }
}
