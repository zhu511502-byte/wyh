import Foundation
import SwiftUI
import UIKit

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

    @State private var applyAllDevices = true
    @State private var pendingBatch: PendingBatchChange?
    @State private var batchLookup = false
    @State private var applyMessage = ""
    @State private var applyIsError = false
    @State private var facePreview: HikFacePreview?
    @State private var faceLoadingId = ""
    @State private var faceError = ""

    @State private var eventTarget: HikUser?
    @State private var events: [HikEvent] = []
    @State private var loadingEvents = false
    @State private var eventError: String?

    @State private var showDeviceEditor = false
    @State private var editorDevice: HikDevice?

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
        .alert(item: $pendingBatch) { change in
            Alert(
                title: Text(change.items.count > 1 ? "同时修改 \(change.items.count) 台设备" : "确认修改人员类型"),
                message: Text(batchAlertMessage(change)),
                primaryButton: .default(Text("确认修改")) {
                    Task { await applyBatch(change) }
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
        .fullScreenCover(item: $facePreview) { preview in
            HikFaceView(image: preview.image, title: preview.title) {
                facePreview = nil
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

                Toggle(isOn: $applyAllDevices) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("同时修改所有设备")
                        Text("\(store.devices.count) 台设备一次提交")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(batchLookup)

                if batchLookup {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在核对各设备的人员记录…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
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

            if !faceError.isEmpty {
                Text(faceError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if !applyMessage.isEmpty {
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
                                    applyMessage = ""
                                    applyIsError = false
                                    if applyAllDevices {
                                        Task { await prepareBatch(user: user, newType: option.value) }
                                    } else {
                                        guard let device else { return }
                                        pendingBatch = PendingBatchChange(
                                            name: user.name,
                                            employeeNo: user.employeeNo,
                                            newType: option.value,
                                            items: [HikBatchItem(device: device, user: user)]
                                        )
                                    }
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
                                Task { await loadFace(user) }
                            } label: {
                                if faceLoadingId == user.id {
                                    HStack(spacing: 4) {
                                        ProgressView().scaleEffect(0.6)
                                        Text("人脸")
                                    }
                                    .font(.caption.weight(.semibold))
                                } else {
                                    Label("人脸", systemImage: "photo")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            .disabled(!faceLoadingId.isEmpty)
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
        applyMessage = ""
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

    private func passwordFor(_ device: HikDevice) -> String {
        let stored = store.password(for: device)
        if !stored.isEmpty { return stored }
        if !password.isEmpty {
            store.setPassword(password, for: device)
            return password
        }
        return ""
    }

    private func batchAlertMessage(_ change: PendingBatchChange) -> String {
        var lines: [String] = []
        for item in change.items {
            let from = HikUserType.label(item.user.userType)
            let to = HikUserType.label(change.newType)
            lines.append("\(item.device.name)：\(from) → \(to)")
        }
        lines.append("")
        lines.append("姓名：\(change.name)")
        lines.append("工号：\(change.employeeNo)")
        lines.append("修改前会按设备分别备份原记录。")
        return lines.joined(separator: "\n")
    }

    /// 批量修改前，逐台设备按工号精确查询，确认人员是否存在及其当前类型。
    private func prepareBatch(user: HikUser, newType: String) async {
        guard !batchLookup else { return }
        batchLookup = true
        applyMessage = ""
        applyIsError = false
        var items: [HikBatchItem] = []
        for device in store.devices {
            let pwd = passwordFor(device)
            guard !pwd.isEmpty else {
                applyMessage = "\(device.name) 未设置密码，请先在设备参数里填写"
                applyIsError = true
                batchLookup = false
                return
            }
            do {
                let found = try await HikClient.shared.exactUser(
                    device: device,
                    username: device.username,
                    password: pwd,
                    employeeNo: user.employeeNo
                )
                if let found {
                    items.append(HikBatchItem(device: device, user: found))
                }
            } catch {
                applyMessage = "\(device.name) 查询失败：\(error.localizedDescription)"
                applyIsError = true
                batchLookup = false
                return
            }
        }
        batchLookup = false
        guard !items.isEmpty else {
            applyMessage = "所选设备里都没有找到该人员"
            applyIsError = true
            return
        }
        if items.count == 1 {
            applyMessage = "只有 \(items[0].device.name) 有该人员，将单独修改"
            applyIsError = false
        }
        pendingBatch = PendingBatchChange(
            name: user.name,
            employeeNo: user.employeeNo,
            newType: newType,
            items: items
        )
    }

    /// 逐台设备备份并提交修改，逐台回读校验。
    private func applyBatch(_ change: PendingBatchChange) async {
        var lines: [String] = []
        var failed = false
        var successCount = 0

        for item in change.items {
            let device = item.device
            let pwd = passwordFor(device)
            guard !pwd.isEmpty else {
                lines.append("\(device.name)：未设置密码，跳过")
                failed = true
                continue
            }
            if item.user.userType == change.newType {
                lines.append("\(device.name)：已是 \(HikUserType.label(change.newType))，跳过")
                continue
            }
            let backupPath = HikBackup.save(device: device, user: item.user, newType: change.newType)
            do {
                let after = try await HikClient.shared.modify(
                    device: device,
                    username: device.username,
                    password: pwd,
                    user: item.user,
                    newType: change.newType
                )
                if let after, after.userType == change.newType {
                    successCount += 1
                    var line = "\(device.name)：成功（回读 \(after.userType)，人脸 \(after.numOfFace)）"
                    if let savedPath = backupPath {
                        line += "，备份 " + savedPath
                    }
                    lines.append(line)
                    results = results.map { $0.employeeNo == after.employeeNo ? after : $0 }
                    AuditLog.shared.addEvent("门禁类型修改：\(device.name) \(change.name) \(item.user.userType)→\(change.newType) 回读 \(after.userType)")
                } else {
                    failed = true
                    lines.append("\(device.name)：回读不一致（\(after?.userType ?? "空")），请重试")
                    AuditLog.shared.addEvent("门禁类型修改回读异常：\(device.name) \(change.name)")
                }
            } catch {
                failed = true
                lines.append("\(device.name)：失败（\(error.localizedDescription)）")
                AuditLog.shared.addEvent("门禁类型修改失败：\(device.name) \(change.name) \(error.localizedDescription)")
            }
        }

        if successCount > 0 {
            lines.insert("已修改 \(successCount) 台设备：\(change.name) → \(HikUserType.label(change.newType))", at: 0)
        }
        applyMessage = lines.joined(separator: "\n")
        applyIsError = failed
    }

    private func loadFace(_ user: HikUser) async {
        guard let device else { return }
        let pwd = passwordFor(device)
        guard !pwd.isEmpty else {
            faceError = "请先填写设备密码"
            return
        }
        faceLoadingId = user.id
        faceError = ""
        do {
            let data = try await HikClient.shared.fetchImage(
                urlString: user.faceURL,
                username: device.username,
                password: pwd
            )
            if let image = UIImage(data: data) {
                facePreview = HikFacePreview(image: image, title: "\(user.name)（\(user.employeeNo)）")
            } else {
                faceError = "设备返回的图片无法解析"
            }
        } catch {
            faceError = "人脸图读取失败：\(error.localizedDescription)"
        }
        faceLoadingId = ""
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

// MARK: - 批量修改

struct HikBatchItem: Identifiable {
    let device: HikDevice
    let user: HikUser
    var id: String { device.id }
}

struct PendingBatchChange: Identifiable {
    let id = UUID()
    let name: String
    let employeeNo: String
    let newType: String
    let items: [HikBatchItem]
}

// MARK: - 人脸预览

struct HikFacePreview: Identifiable {
    let id = UUID()
    let image: UIImage
    let title: String
}

struct HikFaceView: View {
    let image: UIImage
    let title: String
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .ignoresSafeArea(edges: .bottom)
            VStack {
                HStack {
                    Text(title)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(16)
                    }
                    .accessibilityLabel("关闭人脸图")
                }
                Spacer()
            }
        }
    }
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