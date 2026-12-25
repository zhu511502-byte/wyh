import Foundation

/// 管理后台只读接口客户端：独立 token（请求头 `token`，Sa-Token），与小程序 token 不通用。
actor AdminAPI {
    static let shared = AdminAPI()

    private let baseURL: URL
    private let session: URLSession
    private let jsonDecoder = JSONDecoder()

    private init() {
        self.baseURL = URL(string: MayConfig.baseURLString)!

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpAdditionalHeaders = ["Accept": "application/json"]
        self.session = URLSession(configuration: config)
    }

    // MARK: - 底层请求

    private func send(
        method: String,
        path: String,
        query: [String: String] = [:],
        body: [String: JSONValue]? = nil,
        token: String
    ) async throws -> JSONValue {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var components = URLComponents(url: baseURL.appendingPathComponent(cleanPath), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        if !query.isEmpty {
            components.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        }
        guard let url = components.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: "token")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.network("无 HTTP 响应")
            }
            guard http.statusCode == 200 else {
                throw APIError.http(http.statusCode)
            }
            let root: JSONValue
            do {
                root = try jsonDecoder.decode(JSONValue.self, from: data)
            } catch {
                throw APIError.decoding("响应不是合法 JSON")
            }
            let code = root["code"]?.intValue
            let message = root["msg"]?.stringValue ?? root["message"]?.stringValue ?? ""
            if code == 401 { throw APIError.unauthorized }
            if let code, code != 200 {
                throw APIError.business(code, message.isEmpty ? "请求失败" : message)
            }
            return root["data"] ?? .null
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.network(error.localizedDescription)
        }
    }

    // MARK: - 登录

    /// 取图形验证码（4 位数字，一次有效）。
    func captcha() async throws -> AdminCaptcha {
        let data = try await send(method: "GET", path: "/auth/b/getPicCaptcha", token: "")
        let base64 = data["validCodeBase64"]?.stringValue ?? ""
        let reqNo = data["validCodeReqNo"]?.stringValue ?? ""
        guard !base64.isEmpty, !reqNo.isEmpty else {
            throw APIError.decoding("验证码响应缺少字段")
        }
        return AdminCaptcha(imageBase64: base64, reqNo: reqNo)
    }

    /// SM2 加密口令登录，返回 Sa-Token。
    func login(
        account: String,
        passwordCipherHex: String,
        validCode: String,
        reqNo: String
    ) async throws -> String {
        let data = try await send(
            method: "POST",
            path: "/auth/b/doLogin",
            body: [
                "account": .string(account),
                "password": .string(passwordCipherHex),
                "validCode": .string(validCode),
                "validCodeReqNo": .string(reqNo)
            ],
            token: ""
        )
        guard let token = data.stringValue, !token.isEmpty else {
            throw APIError.decoding("登录响应缺少 token")
        }
        return token
    }

    /// 当前登录用户与角色。
    func me(token: String) async throws -> AdminUser {
        let data = try await send(method: "GET", path: "/auth/b/getLoginUser", token: token)
        return AdminUser(json: data)
    }

    // MARK: - 数据查询

    /// 分页查询：GET 走 query，POST 走 JSON body；非分页接口直接取数组。
    func page(
        dataset: AdminDataset,
        params: [String: String],
        page: Int,
        size: Int,
        token: String
    ) async throws -> AdminPage {
        var query: [String: String] = [:]
        for (key, value) in params where !value.isEmpty {
            query[key] = value
        }

        if dataset.nonPaged {
            let data = try await send(method: dataset.method, path: dataset.path, query: query, token: token)
            let records = data.arrayValue ?? extractRecords(data)
            return AdminPage(records: records, total: records.count, pages: 1, current: 1, size: records.count)
        }

        var result: JSONValue
        if dataset.method.uppercased() == "POST" {
            var body: [String: JSONValue] = query.mapValues { JSONValue.string($0) }
            body["current"] = .int(Int64(page))
            body["size"] = .int(Int64(size))
            result = try await send(method: "POST", path: dataset.path, body: body, token: token)
        } else {
            var postQuery = query
            postQuery["current"] = "\(page)"
            postQuery["size"] = "\(size)"
            result = try await send(method: "GET", path: dataset.path, query: postQuery, token: token)
        }
        return decodePage(result)
    }

    /// 详情：`<detailPath>?id=<id>`。
    func detail(path: String, id: String, token: String) async throws -> JSONValue {
        try await send(method: "GET", path: path, query: ["id": id], token: token)
    }

    private func extractRecords(_ data: JSONValue) -> [JSONValue] {
        if let records = data["records"]?.arrayValue { return records }
        if let list = data["list"]?.arrayValue { return list }
        if let rows = data["rows"]?.arrayValue { return rows }
        if let items = data["items"]?.arrayValue { return items }
        if let content = data["content"]?.arrayValue { return content }
        if let page = data["page"]?.objectValue { return extractRecords(.object(page)) }
        return data.arrayValue ?? []
    }

    private func decodePage(_ data: JSONValue) -> AdminPage {
        if let array = data.arrayValue {
            return AdminPage(records: array, total: array.count, pages: 1, current: 1, size: array.count)
        }
        let container = data["page"]?.objectValue ?? data.objectValue ?? [:]
        let records = extractRecords(.object(container))
        let total = container["total"]?.intValue ?? records.count
        let size = max(1, container["size"]?.intValue ?? records.count)
        let current = container["current"]?.intValue ?? 1
        let pages = container["pages"]?.intValue ?? max(1, Int(ceil(Double(total) / Double(size))))
        return AdminPage(records: records, total: total, pages: pages, current: current, size: size)
    }
}