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
            ScrollView {
                VStack(spacing: 14) {
                    currentCard
                    accountsCard
                    manualTokenCard
                    infoCard
                }
                .padding(14)
                .padding(.bottom, 20)
            }
            .background(LiquidGlassBackground())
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

    private var currentCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.mayPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tokenStore.activeAccount?.displayName ?? (tokenStore.hasToken ? "Token 已设置" : "尚未设置 Token"))
                            .font(.headline)
                        Text(tokenStore.source)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    StatusBadge(text: tokenStore.hasToken ? "可用" : "缺失", color: tokenStore.hasToken ? .green : .orange)
                }

                if let active = tokenStore.activeAccount {
                    InfoRow(label: "账号", value: active.maskedAccount, monospaced: true)
                    InfoRow(label: "角色", value: active.roleText)
                    if !active.className.isEmpty {
                        InfoRow(label: "班级", value: active.className)
                    }
                    if !active.idCard.isEmpty {
                        InfoRow(label: "身份证", value: PII.idCard(active.idCard), monospaced: true)
                    }
                    InfoRow(label: "Token", value: active.maskedToken, monospaced: true)
                    InfoRow(label: "登录时间", value: MayConfig.timestampString(active.lastLoginAt))
                } else if tokenStore.hasToken {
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
    }

    private var accountsCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("账号管理", systemImage: "person.2.badge.gearshape.fill")
                        .font(.headline)
                    Spacer()
                    Text("\(tokenStore.accounts.count) 个账号")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if tokenStore.accounts.isEmpty {
                    EmptyStateView(
                        title: "还没有保存的账号",
                        subtitle: "点击下方「登录小程序账号」，登录成功后自动保存 token 与用户资料",
                        icon: "person.badge.plus"
                    )
                } else {
                    ForEach(tokenStore.accounts) { account in
                        accountRow(account)
                        if account.id != tokenStore.accounts.last?.id {
                            Divider().opacity(0.4)
                        }
                    }
                }

                Button {
                    openLogin(prefill: nil)
                } label: {
                    Label("登录小程序账号", systemImage: "person.badge.key.fill")
                }
                .buttonStyle(GlassPrimaryButtonStyle())
            }
        }
    }

    private func accountRow(_ account: SavedAccount) -> some View {
        let isActive = tokenStore.activeAccountId == account.id
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(account.displayName)
                        .font(.subheadline.weight(.semibold))
                    if isActive {
                        StatusBadge(text: "当前", color: .green)
                    }
                }
                Text("\(account.maskedAccount) · \(account.roleText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("Token \(account.maskedToken) · \(MayConfig.timestampString(account.lastLoginAt))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !isActive {
                Button("切换") {
                    tokenStore.switchTo(account)
                    onSaved()
                    dismiss()
                }
                .buttonStyle(GlassPillButtonStyle())
            } else {
                Button {
                    openLogin(prefill: account)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(GlassIconButtonStyle(size: 30))
                .accessibilityLabel("重新登录 \(account.displayName)")
            }

            Button(role: .destructive) {
                pendingDelete = account
                showDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(GlassIconButtonStyle(tint: .red, size: 30))
            .accessibilityLabel("删除 \(account.displayName)")
        }
    }

    private var manualTokenCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                Label("手动 Token", systemImage: "key.fill")
                    .font(.headline)
                Text("直接粘贴 token-MAY_ATTENDANCE。保存后退出账号激活状态，改为手动 Token 模式。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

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
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.tertiarySystemFill)))

                HStack(spacing: 10) {
                    Button {
                        tokenStore.save(input)
                        input = ""
                        onSaved()
                        dismiss()
                    } label: {
                        Label("保存手动 Token", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(GlassPrimaryButtonStyle())
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(role: .destructive) {
                        tokenStore.clear()
                        input = ""
                        onSaved()
                    } label: {
                        Label("清除", systemImage: "trash")
                    }
                    .buttonStyle(GlassPillButtonStyle(tint: .red))
                }
            }
        }
    }

    private var infoCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 6) {
                Label("登录说明", systemImage: "info.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.mayPrimary)
                Text("登录接口：POST /auth/may/attendance/login，参数 account + SM2 加密后的密码（C1C3C2，本地 C 实现，公钥内置）。成功后自动保存 token 与用户资料；勾选「记住密码」时密码存入系统 Keychain，删除账号时一并清除。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LabeledContent("内置 Token", value: tokenStore.bundledDefaultToken.isEmpty ? "未注入" : "已注入")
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
