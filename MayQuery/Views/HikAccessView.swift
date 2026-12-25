import Foundation
import SwiftUI

// MARK: - 门禁人员类型工具（海康 ISAPI）

@MainActor
struct HikAccessView: View {
    @StateObject private var store = HikDeviceStore.shared
    @State private var selectedId: String = ""
    @State private var password: String = ""
    @State private var deviceInfo: HikDeviceInfo?
    @State private var acsConfig: HikAcsConfig?
    @State private var testing = false
    @State private var statusMessage: String?
    @State private var statusIsError = false

    @State private var keyword = ""
    @State private var results: [HikUser] = []
    @State private var searching = false
    @State private var searchError: String?

    @State private var pendingChange: PendingTypeChange?
    @State private var applyMessage: String?
    @State private var applyIsError = false

    @State private var eventTarget: HikUser?
    @State private var events: [HikEvent] = []
    @State private var loadingEvents = false
    @State private var eventError: String?

    @State private var showDeviceEditor = false
    @State private var editorDevice: HikDevice?
    @State private var previewItem: ImagePreviewItem?

    private var device: HikDevice? {
        store.devices.first { $0.id == selectedId } ?? store.devices.first
    }

    var body: some View {
        List {
            deviceSection
            if deviceInfo != nil || acsConfig != nil {
                statusSection
            }
            searchSection
            if !results.isEmpty {
                resultSection
            }
            if eventTarget != nil {
                eventSection
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("门禁人员类型")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    editorDevice = nil
                    showDeviceEditor = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新增设备")
                Button {
                    editorDevice = device
                    showDeviceEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("设备参数")
            }
        }
        .sheet(isPresented: $showDeviceEditor) {
            HikDeviceEditor(store: store, device: editorDevice)
        }
        .alert(item: $pendingChange) { change in
            Alert(
                title: Text("确认修改人员类型"),
                message: Text("将 \(change.user.name)（\(change.user.employeeNo)）在 \(change.deviceName) 的 userType 从 \(change.oldType) 改为 \(change.newType)。修改前会自动备份原记录。"),
                primaryButton: .default(Text("确认修改")) {
                    Task { await apply(change) }
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
        .fullScreenCover(item: $previewItem) { item in
            FullscreenImageView(urlString: item.url) {
                previewItem = nil
            }
        }
        .task {
            if selectedId.isEmpty { selectedId = device?.id ?? "" }
            if password.isEmpty, let device { password = store.password(for: device) }
        }
        .onChange(of: selectedId) { _ in
            if let device { password = store.password(for: device) }
            deviceInfo = nil
            acsConfig = nil
            results = []
            events = []
            eventTarget = nil
            statusMessage = nil
        }
    }

    // MARK: 设备

    private var deviceSection: some View {
        Section {
            if store.devices.isEmpty {
                Text("还没有设备")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Picker("设备", selection: $selectedId) {
                    ForEach(store.devices) { item in
                        Text("\(item.name) · \(item.address)").tag(item.id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                HStack(spacing: 8) {
                    Text("密码")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SecureField("设备管理员密码", text: $password)
                        .textContentType(.password)
                        .onSubmit {
                            if let device { store.setPassword(password, for: device) }
                        }
                    Button("保存") {
                        if let device { store.setPassword(password, for: device) }
                    }
                    .font(.caption.weight(.semibold))
                }

                Button {
                    Task { await testConnection() }
                } label: {
                    HStack {
                        Label("测试连接", systemImage: "antenna.radiowaves.left.and.right")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled(testing || password.isEmpty)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(statusIsError ? .red : .green)
                }
            }
        } header: {
            Text("设备")
        }
    }

    // MARK: 远程核验状态

    private var statusSection: some View {
        Section {
            if let deviceInfo {
                LabeledContent("型号", value: deviceInfo.model)
                LabeledContent("序列号", value: deviceInfo.serialNumber)
                LabeledContent("固件", value: deviceInfo.firmwareVersion)
            }
            if let acsConfig {
                LabeledContent("远程核验", value: acsConfig.remoteCheckEnabled ? "开启" : "关闭")
                LabeledContent("核验人员类型", value: acsConfig.userTypesText)
                LabeledContent("人员总数", value: "\(acsConfig.peopleCount)")
            }
        } header: {
            Text("设备状态")
        }
    }

    // MARK: 查询

    private var searchSection: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("姓名 / 工号（身份证号）", text: $keyword)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }
                Button("搜索") {
                    Task { await search() }
                }
                .font(.caption.weight(.semibold))
                .disabled(searching || keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if searching {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在查询…").font(.footnote).foregroundStyle(.secondary)
                }
            }

            if let searchError {
                Text(searchError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if let applyMessage {
                Text(applyMessage)
                    .font(.footnote)
                    .foregroundStyle(applyIsError ? .red : .green)
            }
        } header: {
            Text("人员查询")
        }
    }

    private var resultSection: some View {
        Section {
            ForEach(results) { user in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(user.name.isEmpty ? "未知姓名" : user.name)
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 4)
                        StatusBadge(text: user.typeLabel, color: .indigo)
                    }

                    Text(user.employeeNo)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    HStack(spacing: 10) {
                        Label("人脸 \(user.numOfFace)", systemImage: "person.crop.square")
                        Label("门权限 \(user.doorRight.isEmpty ? "—" : user.doorRight)", systemImage: "door.left.hand.open")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    Text(user.validText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Menu {
                            ForEach(HikUserType.options) { option in
                                Button(option.label) {
                                    guard option.value != user.userType else {
                                        applyMessage = "已是该类型，无需修改"
                                        applyIsError = false
                                        return
                                    }
                                    guard let device else { return }
                                    pendingChange = PendingTypeChange(
                                        deviceId: device.id,
                                        deviceName: device.name,
                                        user: user,
                                        oldType: user.userType,
                                        newType: option.value
                                    )
                                }
                            }
                        } label: {
                            Label("修改类型", systemImage: "square.and.pencil")
                                .font(.caption.weight(.semibold))
                        }

                        Button {
                            Task { await loadEvents(for: user) }
                        } label: {
                            Label("事件", systemImage: "clock.arrow.circlepath")
                                .font(.caption.weight(.semibold))
                        }

                        if !user.faceURL.isEmpty {
                            Button {
                                previewItem = ImagePreviewItem(url: user.faceURL)
                            } label: {
                                Label("人脸", systemImage: "photo")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        Spacer()
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("查询结果 · \(results.count)")
        }
    }

    // MARK: 事件

    private var eventSection: some View {
        Section {
            if loadingEvents {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在读取事件…").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let eventError {
                Text(eventError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            if !loadingEvents && events.isEmpty && eventError == nil {
                Text("没有事件记录")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(events) { event in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(event.time)
                            .font(.caption.weight(.medium))
                        Spacer()
                        StatusBadge(
                            text: event.hasRemoteCheck ? "远程核验 \(event.remoteCheckLabel)" : "本地核验",
                            color: event.hasRemoteCheck ? .orange : .green
                        )
                    }
                    Text("\(event.name) · \(HikUserType.label(event.userType)) · \(event.verifyMode)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 1)
            }
        } header: {
            Text(eventHeader)
        }
    }

    private var eventHeader: String {
        guard let eventTarget else { return "最近事件" }
        return "最近事件 · \(eventTarget.name)"
    }

    // MARK: 动作

    private func testConnection() async {
        guard let device else { return }
        store.setPassword(password, for: device)
        testing = true
        statusMessage = nil
        statusIsError = false
        do {
            let info = try await HikClient.shared.deviceInfo(
                device: device,
                username: device.username,
                password: password
            )
            let cfg = try await HikClient.shared.acsConfig(
                device: device,
                username: device.username,
                password: password
            )
            deviceInfo = info
            acsConfig = cfg
            statusMessage = "已连接：\(info.model) · 固件 \(info.firmwareVersion)"
            statusIsError = false
            AuditLog.shared.addEvent("门禁设备连接成功：\(device.name) \(info.model)")
        } catch {
            deviceInfo = nil
            acsConfig = nil
            statusMessage = error.localizedDescription
            statusIsError = true
        }
        testing = false
    }

    private func search() async {
        guard let device else { return }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.setPassword(password, for: device)
        searching = true
        searchError = nil
        applyMessage = nil
        let byEmployeeNo = trimmed.count >= 15 && trimmed.allSatisfy { $0.isNumber || $0 == "X" || $0 == "x" }
        do {
            results = try await HikClient.shared.search(
                device: device,
                username: device.username,
                password: password,
                keyword: trimmed,
                byEmployeeNo: byEmployeeNo
            )
            if results.isEmpty { searchError = "没有匹配的人员" }
        } catch {
            results = []
            searchError = error.localizedDescription
        }
        searching = false
    }

    private func apply(_ change: PendingTypeChange) async {
        guard let device = store.devices.first(where: { $0.id == change.deviceId }) else { return }
        let pwd = store.password(for: device)
        guard !pwd.isEmpty else {
            applyMessage = "请先填写设备密码"
            applyIsError = true
            return
        }
        applyMessage = nil
        applyIsError = false
        let backupPath = HikBackup.save(device: device, user: change.user, newType: change.newType)
        do {
            let after = try await HikClient.shared.modify(
                device: device,
                username: device.username,
                password: pwd,
                user: change.user,
                newType: change.newType
            )
            if let after {
                if after.userType == change.newType {
                    applyMessage = "修改成功：\(after.name) → \(after.typeLabel)（回读一致，人脸 \(after.numOfFace)）"
                    applyIsError = false
                } else {
                    applyMessage = "提交成功但回读为 \(after.userType)，请重试"
                    applyIsError = true
                }
                results = results.map { $0.employeeNo == after.employeeNo ? after : $0 }
                AuditLog.shared.addEvent("门禁类型修改：\(device.name) \(change.user.name) \(change.oldType)→\(change.newType) 回读 \(after.userType)")
            } else {
                applyMessage = "提交成功，但回读为空，请手动查询确认"
                applyIsError = true
            }
            if let savedPath = backupPath {
                applyMessage += "\n备份：" + savedPath
            }
        } catch {
            applyMessage = "修改失败：\(error.localizedDescription)"
            applyIsError = true
            AuditLog.shared.addEvent("门禁类型修改失败：\(device.name) \(change.user.name) \(error.localizedDescription)")
        }
    }

    private func loadEvents(for user: HikUser) async {
        guard let device else { return }
        eventTarget = user
        loadingEvents = true
        eventError = nil
        events = []
        do {
            events = try await HikClient.shared.events(
                device: device,
                username: device.username,
                password: store.password(for: device),
                employeeNo: user.employeeNo
            )
        } catch {
            eventError = error.localizedDescription
        }
        loadingEvents = false
    }
}

// MARK: - 待确认的类型修改

struct PendingTypeChange: Identifiable {
    let id = UUID()
    let deviceId: String
    let deviceName: String
    let user: HikUser
    let oldType: String
    let newType: String
}

// MARK: - 设备参数编辑

@MainActor
struct HikDeviceEditor: View {
    @ObservedObject var store: HikDeviceStore
    @Environment(\.dismiss) private var dismiss
    let device: HikDevice?

    @State private var name = ""
    @State private var host = ""
    @State private var port = ""
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("名称") {
                        TextField("大门出口1", text: $name)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("地址") {
                        TextField("117.139.129.135", text: $host)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.numbersAndPunctuation)
                    }
                    LabeledContent("端口") {
                        TextField("9100", text: $port)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                    }
                    LabeledContent("账号") {
                        TextField("admin", text: $username)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    HStack {
                        Label("密码", systemImage: "lock")
                        Spacer()
                        SecureField("设备密码", text: $password)
                            .multilineTextAlignment(.trailing)
                    }
                }

                if let device {
                    Section {
                        Button("删除该设备", role: .destructive) {
                            store.remove(device)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(device == nil ? "新增设备" : "设备参数")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(host.isEmpty || port.isEmpty || username.isEmpty)
                }
            }
            .task {
                if let device {
                    name = device.name
                    host = device.host
                    port = "\(device.port)"
                    username = device.username
                    password = store.password(for: device)
                }
            }
        }
    }

    private func save() {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let portValue = Int(port.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let entity = HikDevice(
            id: device?.id ?? "hik-\(trimmedHost)-\(portValue)",
            name: trimmedName.isEmpty ? trimmedHost : trimmedName,
            host: trimmedHost,
            port: portValue,
            username: trimmedUser
        )
        store.upsert(entity)
        store.setPassword(password, for: entity)
        dismiss()
    }
}