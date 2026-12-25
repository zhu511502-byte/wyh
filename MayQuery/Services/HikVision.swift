import Foundation
import CryptoKit

// MARK: - 门禁设备配置

struct HikDevice: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var host: String
    var port: Int
    var username: String

    var address: String { "\(host):\(port)" }
}

@MainActor
final class HikDeviceStore: ObservableObject {
    static let shared = HikDeviceStore()

    @Published private(set) var devices: [HikDevice]

    private let defaultsKey = "hikDevices"

    private init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([HikDevice].self, from: data),
           !decoded.isEmpty {
            self.devices = decoded
        } else {
            self.devices = [
                HikDevice(id: "exit1", name: "大门出口1", host: "117.139.129.135", port: 9100, username: "admin"),
                HikDevice(id: "exit2", name: "大门出口2", host: "117.139.129.135", port: 9101, username: "admin")
            ]
        }
    }

    func password(for device: HikDevice) -> String {
        KeychainStore.password(for: "hik.\(device.id)") ?? ""
    }

    func setPassword(_ password: String, for device: HikDevice) {
        if password.isEmpty {
            KeychainStore.deletePassword(for: "hik.\(device.id)")
        } else {
            _ = KeychainStore.setPassword(password, for: "hik.\(device.id)")
        }
    }

    func upsert(_ device: HikDevice) {
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        persist()
    }

    func remove(_ device: HikDevice) {
        devices.removeAll { $0.id == device.id }
        KeychainStore.deletePassword(for: "hik.\(device.id)")
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(devices) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}

// MARK: - 设备数据模型

struct HikDeviceInfo {
    let deviceName: String
    let model: String
    let serialNumber: String
    let firmwareVersion: String
    let macAddress: String
}

struct HikAcsConfig {
    let remoteCheckEnabled: Bool
    let userTypes: [String]
    let verifyMode: Int
    let timeout: Int
    let peopleCount: Int

    var userTypesText: String {
        userTypes.isEmpty ? "—" : userTypes.joined(separator: "、")
    }
}

struct HikUser: Identifiable, Hashable {
    let raw: JSONValue

    var employeeNo: String { raw["employeeNo"]?.stringValue ?? "" }
    var name: String { raw["name"]?.stringValue ?? "" }
    var userType: String { raw["userType"]?.stringValue ?? "" }
    var numOfFace: Int { raw["numOfFace"]?.intValue ?? 0 }
    var doorRight: String { raw["doorRight"]?.stringValue ?? "" }
    var faceURL: String { raw["faceURL"]?.stringValue ?? "" }
    var beginTime: String { raw["Valid"]?["beginTime"]?.stringValue ?? "" }
    var endTime: String { raw["Valid"]?["endTime"]?.stringValue ?? "" }

    var validText: String {
        let parts = [beginTime, endTime].filter { !$0.isEmpty }
        return parts.isEmpty ? "—" : parts.joined(separator: " → ")
    }

    var id: String { employeeNo.isEmpty ? name : employeeNo }

    var typeLabel: String { HikUserType.label(userType) }
}

struct HikEvent: Identifiable, Hashable {
    let raw: JSONValue

    var time: String { raw["time"]?.stringValue ?? "" }
    var name: String { raw["name"]?.stringValue ?? "" }
    var employeeNo: String { raw["employeeNoString"]?.stringValue ?? "" }
    var userType: String { raw["userType"]?.stringValue ?? "" }
    var verifyMode: String { raw["currentVerifyMode"]?.stringValue ?? "" }
    var remoteCheckResult: String { raw["remoteCheckResult"]?.stringValue ?? "" }
    var pictureURL: String { raw["pictureURL"]?.stringValue ?? "" }
    var hasRemoteCheck: Bool { raw["remoteCheckResult"] != nil }

    var remoteCheckLabel: String {
        switch remoteCheckResult.lowercased() {
        case "success": return "成功"
        case "failure": return "失败"
        case "": return "—"
        default: return remoteCheckResult
        }
    }

    var id: String {
        let serial = raw["serialNo"]?.stringValue ?? ""
        return "\(time)|\(serial)|\(employeeNo)"
    }
}

struct HikTypeOption: Identifiable, Hashable {
    let value: String
    let label: String
    var id: String { value }
}

enum HikUserType {
    static let options: [HikTypeOption] = [
        HikTypeOption(value: "normal", label: "普通用户"),
        HikTypeOption(value: "visitor", label: "访客"),
        HikTypeOption(value: "blackList", label: "黑名单（禁止通行）"),
        HikTypeOption(value: "custom1", label: "自定义1"),
        HikTypeOption(value: "custom2", label: "自定义2"),
        HikTypeOption(value: "custom3", label: "自定义3"),
        HikTypeOption(value: "custom4", label: "自定义4"),
        HikTypeOption(value: "custom5", label: "自定义5")
    ]

    static func label(_ value: String) -> String {
        options.first(where: { $0.value == value })?.label ?? (value.isEmpty ? "—" : value)
    }
}

enum HikError: LocalizedError {
    case invalidURL
    case timeout
    case unauthorized
    case http(Int, String)
    case parse(String)
    case business(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "设备地址无效"
        case .timeout:
            return "连接设备超时（检查地址、端口与网络）"
        case .unauthorized:
            return "设备认证失败（账号或密码错误）"
        case .http(let code, let message):
            return message.isEmpty ? "设备返回 HTTP \(code)" : "设备返回 HTTP \(code)：\(message)"
        case .parse(let message):
            return message
        case .business(let message):
            return message
        }
    }
}

// MARK: - ISAPI 客户端（HTTP Digest）

actor HikClient {
    static let shared = HikClient()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        self.session = URLSession(configuration: config)
    }

    // MARK: 设备信息

    func deviceInfo(device: HikDevice, username: String, password: String) async throws -> HikDeviceInfo {
        let data = try await call(
            device: device,
            username: username,
            password: password,
            method: "GET",
            path: "/ISAPI/System/deviceInfo"
        )
        let text = String(data: data, encoding: .utf8) ?? ""
        return HikDeviceInfo(
            deviceName: Self.xmlValue(text, "deviceName"),
            model: Self.xmlValue(text, "model"),
            serialNumber: Self.xmlValue(text, "serialNumber"),
            firmwareVersion: Self.xmlValue(text, "firmwareVersion"),
            macAddress: Self.xmlValue(text, "macAddress")
        )
    }

    func acsConfig(device: HikDevice, username: String, password: String) async throws -> HikAcsConfig {
        let cfgData = try await call(
            device: device,
            username: username,
            password: password,
            method: "GET",
            path: "/ISAPI/AccessControl/AcsCfg?format=json"
        )
        let cfgRoot = try decode(cfgData)
        let cfg = cfgRoot["AcsCfg"] ?? .null
        let enabled = cfg["remoteCheckDoorEnabled"]?.boolValue ?? false
        let types = (cfg["remoteCheckUserTypeList"]?.arrayValue ?? []).compactMap { $0.stringValue }
        let verifyMode = cfg["remoteCheckVerifyMode"]?.intValue ?? 0
        let timeout = cfg["remoteCheckTimeout"]?.intValue ?? 0

        var people = 0
        if let countData = try? await call(
            device: device,
            username: username,
            password: password,
            method: "GET",
            path: "/ISAPI/AccessControl/UserInfo/Count?format=json"
        ), let countRoot = try? decode(countData) {
            people = countRoot["UserInfoCount"]?["userNumber"]?.intValue ?? 0
        }

        return HikAcsConfig(
            remoteCheckEnabled: enabled,
            userTypes: types,
            verifyMode: verifyMode,
            timeout: timeout,
            peopleCount: people
        )
    }

    // MARK: 人员查询

    func search(
        device: HikDevice,
        username: String,
        password: String,
        keyword: String,
        byEmployeeNo: Bool
    ) async throws -> [HikUser] {
        var cond: [String: JSONValue] = [
            "searchID": .string(String(Int(Date().timeIntervalSince1970 * 1000))),
            "searchResultPosition": .int(0),
            "maxResults": .int(30)
        ]
        if byEmployeeNo {
            cond["EmployeeNoList"] = .array([.object(["employeeNo": .string(keyword)])])
        } else {
            cond["fuzzySearch"] = .string(keyword)
        }
        let data = try await call(
            device: device,
            username: username,
            password: password,
            method: "POST",
            path: "/ISAPI/AccessControl/UserInfo/Search?format=json",
            json: ["UserInfoSearchCond": .object(cond)]
        )
        let root = try decode(data)
        let list = root["UserInfoSearch"]?["UserInfo"]?.arrayValue ?? []
        return list.map { HikUser(raw: $0) }
    }

    func exactUser(
        device: HikDevice,
        username: String,
        password: String,
        employeeNo: String
    ) async throws -> HikUser? {
        let users = try await search(
            device: device,
            username: username,
            password: password,
            keyword: employeeNo,
            byEmployeeNo: true
        )
        return users.first(where: { $0.employeeNo == employeeNo }) ?? users.first
    }

    // MARK: 修改人员类型

    /// 只改 userType，其余字段（有效期、门权限、人脸绑定等）原样回传；返回修改后的回读记录。
    func modify(
        device: HikDevice,
        username: String,
        password: String,
        user: HikUser,
        newType: String
    ) async throws -> HikUser? {
        guard var dict = user.raw.objectValue else {
            throw HikError.parse("人员记录格式异常")
        }
        dict.removeValue(forKey: "faceURL")
        dict["userType"] = .string(newType)

        let data = try await call(
            device: device,
            username: username,
            password: password,
            method: "PUT",
            path: "/ISAPI/AccessControl/UserInfo/Modify?format=json",
            json: ["UserInfo": .object(dict)]
        )
        let root = try decode(data)
        let statusCode = root["statusCode"]?.intValue ?? 0
        guard statusCode == 1 else {
            let message = root["statusString"]?.stringValue
                ?? root["subStatusCode"]?.stringValue
                ?? "修改失败"
            throw HikError.business(message)
        }
        return try await exactUser(
            device: device,
            username: username,
            password: password,
            employeeNo: user.employeeNo
        )
    }

    // MARK: 事件查询

    func events(
        device: HikDevice,
        username: String,
        password: String,
        employeeNo: String,
        maxResults: Int = 20
    ) async throws -> [HikEvent] {
        var cond: [String: JSONValue] = [
            "searchID": .string(String(Int(Date().timeIntervalSince1970 * 1000))),
            "searchResultPosition": .int(0),
            "maxResults": .int(Int64(maxResults)),
            "major": .int(0),
            "minor": .int(0),
            "timeReverseOrder": .bool(true)
        ]
        if !employeeNo.isEmpty {
            cond["employeeNoString"] = .string(employeeNo)
        }
        let data = try await call(
            device: device,
            username: username,
            password: password,
            method: "POST",
            path: "/ISAPI/AccessControl/AcsEvent?format=json",
            json: ["AcsEventCond": .object(cond)]
        )
        let root = try decode(data)
        let list = root["AcsEvent"]?["InfoList"]?.arrayValue ?? []
        return list.map { HikEvent(raw: $0) }
    }

    // MARK: 人脸/抓拍图（Digest 认证）

    /// `/LOCALS/...` 图片需要与 ISAPI 相同的 Digest 认证，不能走普通图片加载。
    func fetchImage(urlString: String, username: String, password: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw HikError.invalidURL }
        var uri = url.path
        if let query = url.query, !query.isEmpty { uri += "?" + query }

        let first = try await raw(url: url, method: "GET", body: nil, authorization: nil)
        if first.status == 401 {
            guard let challengeHeader = first.challenge,
                  let authorization = Self.authorization(
                      username: username,
                      password: password,
                      method: "GET",
                      uri: uri,
                      challenge: Self.parseChallenge(challengeHeader)
                  ) else {
                throw HikError.unauthorized
            }
            let second = try await raw(url: url, method: "GET", body: nil, authorization: authorization)
            guard second.status == 200 else { throw HikError.http(second.status, "") }
            return second.data
        }
        guard first.status == 200 else { throw HikError.http(first.status, "") }
        return first.data
    }

    // MARK: 底层

    private func decode(_ data: Data) throws -> JSONValue {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw HikError.parse(text.isEmpty ? "设备返回非 JSON 内容" : String(text.prefix(200)))
        }
        return value
    }

    private func call(
        device: HikDevice,
        username: String,
        password: String,
        method: String,
        path: String,
        json: [String: JSONValue]? = nil
    ) async throws -> Data {
        guard let url = URL(string: "http://\(device.host):\(device.port)\(path)") else {
            throw HikError.invalidURL
        }
        let body: Data? = json == nil ? nil : (try? JSONEncoder().encode(JSONValue.object(json ?? [:])))
        let first = try await raw(url: url, method: method, body: body, authorization: nil)
        if first.status == 401 {
            guard let challengeHeader = first.challenge,
                  let authorization = Self.authorization(
                      username: username,
                      password: password,
                      method: method,
                      uri: path,
                      challenge: Self.parseChallenge(challengeHeader)
                  ) else {
                throw HikError.unauthorized
            }
            let second = try await raw(url: url, method: method, body: body, authorization: authorization)
            if second.status == 401 { throw HikError.unauthorized }
            if second.status != 200 {
                throw HikError.http(second.status, String(data: second.data, encoding: .utf8) ?? "")
            }
            return second.data
        }
        if first.status != 200 {
            throw HikError.http(first.status, String(data: first.data, encoding: .utf8) ?? "")
        }
        return first.data
    }

    private func raw(
        url: URL,
        method: String,
        body: Data?,
        authorization: String?
    ) async throws -> (status: Int, data: Data, challenge: String?) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 12
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let authorization {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw HikError.parse("无 HTTP 响应")
            }
            return (http.statusCode, data, http.value(forHTTPHeaderField: "WWW-Authenticate"))
        } catch let error as HikError {
            throw error
        } catch {
            let ns = error as NSError
            if ns.code == NSURLErrorTimedOut { throw HikError.timeout }
            throw HikError.http(-1, error.localizedDescription)
        }
    }

    // MARK: Digest 计算

    private static func md5(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func parseChallenge(_ header: String) -> [String: String] {
        var result: [String: String] = [:]
        let pattern = "([A-Za-z]+)\\s*=\\s*(?:\"([^\"]*)\"|([^,]*))"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let ns = header as NSString
        for match in regex.matches(in: header, range: NSRange(location: 0, length: ns.length)) {
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            var value = ""
            if match.range(at: 2).location != NSNotFound {
                value = ns.substring(with: match.range(at: 2))
            } else if match.range(at: 3).location != NSNotFound {
                value = ns.substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespaces)
            }
            result[key] = value
        }
        return result
    }

    private static func authorization(
        username: String,
        password: String,
        method: String,
        uri: String,
        challenge: [String: String]
    ) -> String? {
        guard let realm = challenge["realm"], let nonce = challenge["nonce"] else { return nil }
        let ha1 = md5("\(username):\(realm):\(password)")
        let ha2 = md5("\(method):\(uri)")
        let nc = "00000001"
        let cnonce = String(format: "%016llx", UInt64.random(in: 0...UInt64.max))
        let qop = (challenge["qop"] ?? "")
            .components(separatedBy: ",")
            .first?
            .trimmingCharacters(in: .whitespaces) ?? ""

        var parts: [String] = [
            "username=\"\(username)\"",
            "realm=\"\(realm)\"",
            "nonce=\"\(nonce)\"",
            "uri=\"\(uri)\"",
            "algorithm=MD5"
        ]
        if let opaque = challenge["opaque"], !opaque.isEmpty {
            parts.append("opaque=\"\(opaque)\"")
        }

        let response: String
        if qop.isEmpty {
            response = md5("\(ha1):\(nonce):\(ha2)")
        } else {
            response = md5("\(ha1):\(nonce):\(nc):\(cnonce):\(qop):\(ha2)")
            parts.append("qop=\(qop)")
            parts.append("nc=\(nc)")
            parts.append("cnonce=\"\(cnonce)\"")
        }
        parts.append("response=\"\(response)\"")
        return "Digest " + parts.joined(separator: ", ")
    }

    private static func xmlValue(_ text: String, _ key: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<\(key)>([^<]*)</\(key)>") else { return "" }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.range(at: 1).location != NSNotFound else { return "" }
        return ns.substring(with: match.range(at: 1))
    }
}

// MARK: - 修改前备份

enum HikBackup {
    /// 修改前把完整人员记录写成 JSON 备份，返回可读路径。
    @discardableResult
    static func save(device: HikDevice, user: HikUser, newType: String) -> String? {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("门禁备份", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let safeNo = user.employeeNo.replacingOccurrences(of: "/", with: "_")
        let url = dir.appendingPathComponent("\(device.id)_\(safeNo)_\(stamp).json")

        let payload = JSONValue.object([
            "device": .string(device.name),
            "host": .string(device.address),
            "employeeNo": .string(user.employeeNo),
            "name": .string(user.name),
            "oldUserType": .string(user.userType),
            "newUserType": .string(newType),
            "savedAt": .string(MayConfig.nowString()),
            "original": user.raw
        ])
        guard let data = payload.prettyPrinted.data(using: .utf8) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url.path
        } catch {
            return nil
        }
    }
}