import Foundation

enum APIError: LocalizedError, Sendable {
    case invalidURL
    case network(String)
    case http(Int)
    case unauthorized
    case business(Int, String)
    case decoding(String)
    case imageRejected(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "无效的请求地址"
        case .network(let message):
            return "网络错误：\(message)"
        case .http(let code):
            return "HTTP 错误：\(code)"
        case .unauthorized:
            return "Token 失效，请重新设置"
        case .business(let code, let message):
            return "接口错误 \(code)：\(message)"
        case .decoding(let message):
            return "数据解析失败：\(message)"
        case .imageRejected(let message):
            return message
        }
    }
}

enum CompleteProbeOutcome: Sendable {
    case hit
    case business(Int, String)
    case unauthorized
    case network(String)
}

actor MayAPI {
    static let shared = MayAPI()

    private let baseURL: URL
    private let session: URLSession
    private let imageSession: URLSession
    private let jsonDecoder = JSONDecoder()

    private struct PageData {
        let records: [JSONValue]
        let total: Int
        let pages: Int
        let current: Int
        let size: Int
    }

    private init() {
        self.baseURL = URL(string: MayConfig.baseURLString)!

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = MayConfig.apiTimeout
        config.timeoutIntervalForResource = 60
        config.httpAdditionalHeaders = ["Accept": "application/json"]
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)

        let imageConfig = URLSessionConfiguration.ephemeral
        imageConfig.timeoutIntervalForRequest = 20
        imageConfig.timeoutIntervalForResource = 30
        imageConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.imageSession = URLSession(configuration: imageConfig)
    }

    // MARK: - 底层请求

    private func send(
        method: String,
        path: String,
        query: [String: String] = [:],
        body: [String: JSONValue]? = nil,
        token: String,
        log: Bool = true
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
        request.timeoutInterval = MayConfig.apiTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: MayConfig.tokenHeader)
        }
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
        }

        let startedAt = Date()
        do {
            let (data, response) = try await session.data(for: request)
            let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
            guard let http = response as? HTTPURLResponse else {
                if log { AuditLog.shared.record(method: method, path: path, code: nil, durationMs: durationMs, message: "无 HTTP 响应") }
                throw APIError.network("无 HTTP 响应")
            }
            guard http.statusCode == 200 else {
                if log { AuditLog.shared.record(method: method, path: path, code: http.statusCode, durationMs: durationMs, message: "HTTP \(http.statusCode)") }
                throw APIError.http(http.statusCode)
            }
            let root: JSONValue
            do {
                root = try jsonDecoder.decode(JSONValue.self, from: data)
            } catch {
                if log { AuditLog.shared.record(method: method, path: path, code: nil, durationMs: durationMs, message: "响应不是合法 JSON") }
                throw APIError.decoding("响应不是合法 JSON")
            }
            let code = root["code"]?.intValue
            let message = root["msg"]?.stringValue ?? root["message"]?.stringValue ?? ""
            if log {
                AuditLog.shared.record(method: method, path: path, code: code, durationMs: durationMs, message: code == 200 ? "ok" : (message.isEmpty ? "请求失败" : message))
            }
            if code == 401 { throw APIError.unauthorized }
            if let code, code != 200 {
                throw APIError.business(code, message.isEmpty ? "请求失败" : message)
            }
            return root["data"] ?? .null
        } catch let error as APIError {
            throw error
        } catch {
            let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
            if log { AuditLog.shared.record(method: method, path: path, code: nil, durationMs: durationMs, message: "网络异常：\(error.localizedDescription)") }
            throw APIError.network(error.localizedDescription)
        }
    }

    private func request(
        method: String,
        path: String,
        query: [String: String] = [:],
        body: [String: JSONValue]? = nil,
        token: String,
        retries: Int = 2
    ) async throws -> JSONValue {
        var attempt = 0
        while true {
            do {
                return try await send(method: method, path: path, query: query, body: body, token: token)
            } catch let error as APIError {
                if case .network = error, attempt < retries {
                    let delayMs = attempt == 0 ? 300 : 900
                    attempt += 1
                    try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                    continue
                }
                throw error
            }
        }
    }

    /// 分批并发拉取（每批不超过 concurrency 个请求）。
    private func fetchPages(
        from: Int,
        to: Int,
        concurrency: Int,
        _ fetch: @escaping @Sendable (Int) async throws -> [JSONValue]
    ) async throws -> [[JSONValue]] {
        var results: [[JSONValue]] = []
        var start = from
        let width = max(1, concurrency)
        while start <= to {
            let end = min(start + width - 1, to)
            let batch = Array(start...end)
            let batchResults = try await withThrowingTaskGroup(of: (Int, [JSONValue]).self) { group in
                for page in batch {
                    group.addTask {
                        (page, try await fetch(page))
                    }
                }
                var collected: [(Int, [JSONValue])] = []
                for try await item in group {
                    collected.append(item)
                }
                return collected.sorted { $0.0 < $1.0 }.map { $0.1 }
            }
            results.append(contentsOf: batchResults)
            start = end + 1
        }
        return results
    }

    // MARK: - 分页结构兼容

    private func pageData(_ object: [String: JSONValue]) -> PageData {
        let records = object["records"]?.arrayValue
            ?? object["list"]?.arrayValue
            ?? object["rows"]?.arrayValue
            ?? object["items"]?.arrayValue
            ?? object["content"]?.arrayValue
            ?? []
        let total = object["total"]?.intValue ?? records.count
        let size = max(1, object["size"]?.intValue ?? 200)
        let pages = object["pages"]?.intValue ?? max(1, Int(ceil(Double(total) / Double(size))))
        let current = object["current"]?.intValue ?? 1
        return PageData(records: records, total: total, pages: pages, current: current, size: size)
    }

    private func extractPage(_ data: JSONValue) -> PageData {
        if let page = data["page"]?.objectValue {
            return pageData(page)
        }
        if let object = data.objectValue,
           object["records"] != nil || object["list"] != nil || object["rows"] != nil
            || object["items"] != nil || object["content"] != nil {
            return pageData(object)
        }
        if let array = data.arrayValue {
            return PageData(records: array, total: array.count, pages: 1, current: 1, size: array.count)
        }
        return PageData(records: [], total: 0, pages: 1, current: 1, size: 0)
    }

    // MARK: - 登录（SM2 密文密码）

    /// 登录小程序账号：passwordCipherHex 为 SM2 加密后的十六进制密文（C1C3C2）。
    func login(account: String, passwordCipherHex: String) async throws -> LoginResult {
        let data = try await request(
            method: "POST",
            path: "/auth/may/attendance/login",
            body: [
                "account": .string(account),
                "password": .string(passwordCipherHex)
            ],
            token: "",
            retries: 1
        )
        guard let token = data["token"]?.stringValue, !token.isEmpty else {
            throw APIError.decoding("登录响应缺少 token")
        }
        let user = LoginUser(json: data["user"] ?? .null)
        return LoginResult(token: token, user: user)
    }

    // MARK: - 学生查询

    func fetchStudents(date: String, token: String, refresh: Bool = false) async throws -> StudentFetchResult {
        let cacheKey = "students|\(TokenStore.tokenTag(token))|\(date)"
        if !refresh,
           let cached = await MemoryCache.shared.get(cacheKey)?.objectValue,
           let rowsValue = cached["rows"]?.arrayValue {
            let rows = rowsValue.compactMap { StudentDayRecord(json: $0) }
            let timestamp = cached["fetchedAt"]?.doubleValue ?? Date().timeIntervalSince1970
            return StudentFetchResult(rows: rows, fetchedAt: Date(timeIntervalSince1970: timestamp))
        }

        let bodyBase: [String: JSONValue] = [
            "size": .int(200),
            "startDate": .string(date),
            "endDate": .string(date)
        ]
        var firstBody = bodyBase
        firstBody["current"] = .int(1)
        let firstData = try await request(method: "POST", path: "/may/attendance/app/student/page", body: firstBody, token: token)
        let firstPage = extractPage(firstData)
        var allRecords = firstPage.records

        if firstPage.pages > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: firstPage.pages, concurrency: 6) { current in
                var body = bodyBase
                body["current"] = .int(Int64(current))
                let data = try await self.request(method: "POST", path: "/may/attendance/app/student/page", body: body, token: tokenValue)
                return await self.extractPage(data).records
            }
            for pageRecords in rest {
                allRecords.append(contentsOf: pageRecords)
            }
        }

        var seen = Set<String>()
        var unique: [JSONValue] = []
        for record in allRecords {
            let sid = record["studentId"]?.stringValue ?? ""
            let idCard = record["idCard"]?.stringValue ?? ""
            let key = sid.isEmpty ? idCard : sid
            if key.isEmpty || seen.insert(key).inserted {
                unique.append(record)
            }
        }

        let fetchedAt = Date()
        let cacheValue: JSONValue = .object([
            "fetchedAt": .double(fetchedAt.timeIntervalSince1970),
            "rows": .array(unique)
        ])
        await MemoryCache.shared.set(cacheKey, value: cacheValue, ttl: 180)
        let rows = unique.compactMap { StudentDayRecord(json: $0) }
        return StudentFetchResult(rows: rows, fetchedAt: fetchedAt)
    }

    func fetchClasses(token: String, refresh: Bool = false) async throws -> [ClassInfo] {
        let cacheKey = "classes|\(TokenStore.tokenTag(token))"
        if !refresh, let cached = await MemoryCache.shared.get(cacheKey)?.arrayValue {
            return cached.compactMap { ClassInfo(json: $0) }
        }
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/coursePatrol/classPageSelector",
            query: ["current": "1", "size": "200"],
            token: token
        )
        let page = extractPage(data)
        var all = page.records.isEmpty ? (data.arrayValue ?? []) : page.records
        if page.pages > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: page.pages, concurrency: 4) { current in
                let data = try await self.request(
                    method: "GET",
                    path: "/may/attendance/app/coursePatrol/classPageSelector",
                    query: ["current": "\(current)", "size": "200"],
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest {
                all.append(contentsOf: pageRecords)
            }
        }
        await MemoryCache.shared.set(cacheKey, value: .array(all), ttl: 600)
        return all.compactMap { ClassInfo(json: $0) }
    }

    func fetchStudentDetail(date: String, studentId: String, token: String, refresh: Bool = false) async throws -> StudentDetailResult {
        let tag = TokenStore.tokenTag(token)
        let coursesKey = "courses|\(tag)|\(date)|\(studentId)"
        let dormKey = "dorm|\(tag)|\(date)|\(studentId)"

        async let coursesTask = fetchCourses(date: date, studentId: studentId, token: token, cacheKey: coursesKey, refresh: refresh)
        async let dormTask = fetchDorm(date: date, studentId: studentId, token: token, cacheKey: dormKey, refresh: refresh)
        let (courses, dorm) = try await (coursesTask, dormTask)
        return StudentDetailResult(courses: courses, dorm: dorm)
    }

    private func fetchCourses(date: String, studentId: String, token: String, cacheKey: String, refresh: Bool) async throws -> [CourseAttendance] {
        if !refresh, let cached = await MemoryCache.shared.get(cacheKey)?.arrayValue {
            return cached.enumerated().compactMap { pair in CourseAttendance(json: pair.element, index: pair.offset) }
        }
        let data = try await request(
            method: "POST",
            path: "/may/attendance/app/student/list",
            body: ["localDate": .string(date), "studentId": .string(studentId)],
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        await MemoryCache.shared.set(cacheKey, value: .array(array), ttl: 60)
        return array.enumerated().compactMap { pair in CourseAttendance(json: pair.element, index: pair.offset) }
    }

    private func fetchDorm(date: String, studentId: String, token: String, cacheKey: String, refresh: Bool) async throws -> [DormEvent] {
        if !refresh, let cached = await MemoryCache.shared.get(cacheKey)?.arrayValue {
            return cached.enumerated().compactMap { pair in DormEvent(json: pair.element, index: pair.offset) }
        }
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/dormitory/studentDetail",
            query: ["userId": studentId, "attendanceDate": date],
            token: token
        )
        let array = data.arrayValue
            ?? data["events"]?.arrayValue
            ?? data["records"]?.arrayValue
            ?? data["list"]?.arrayValue
            ?? []
        await MemoryCache.shared.set(cacheKey, value: .array(array), ttl: 60)
        return array.enumerated().compactMap { pair in DormEvent(json: pair.element, index: pair.offset) }
    }

    // MARK: - 数据中心（文档第 11 节：WX-09 / WX-10 / 11.8 补充数据）

    private func pagedResult<T>(_ data: JSONValue, map: (JSONValue) -> T?) -> PagedResult<T> {
        let pageInfo = extractPage(data)
        return PagedResult(
            items: pageInfo.records.compactMap { map($0) },
            total: pageInfo.total,
            pages: max(1, pageInfo.pages),
            current: pageInfo.current,
            size: pageInfo.size
        )
    }

    /// WX-09：任意学生 token 可拉取全量人员打卡识别记录（含教职工）与抓拍照片。
    func fetchCommuteRecords(
        date: String,
        type: String,
        keyword: String,
        page: Int,
        size: Int = 100,
        token: String
    ) async throws -> PagedResult<CommuteRecord> {
        var query: [String: String] = [
            "current": "\(page)",
            "size": "\(size)",
            "orgCode": "WYHJSXY",
            "startTime": "\(date) 00:00:00",
            "endTime": "\(date) 23:59:59"
        ]
        if !type.isEmpty { query["type"] = type }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let isCertNo = trimmed.count >= 15 && trimmed.allSatisfy { $0.isNumber || $0 == "X" || $0 == "x" }
            query[isCertNo ? "certNo" : "personName"] = trimmed
        }
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/commuteRecord/myRecordPage",
            query: query,
            token: token
        )
        return pagedResult(data) { CommuteRecord(json: $0) }
    }

    /// 打卡记录总数：传时间范围则统计该区间，不传则统计全时段。
    func fetchCommuteTotal(startTime: String? = nil, endTime: String? = nil, token: String) async throws -> Int {
        var query: [String: String] = ["current": "1", "size": "1", "orgCode": "WYHJSXY"]
        if let startTime, !startTime.isEmpty { query["startTime"] = startTime }
        if let endTime, !endTime.isEmpty { query["endTime"] = endTime }
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/commuteRecord/myRecordPage",
            query: query,
            token: token
        )
        return extractPage(data).total
    }

    /// 当日实时打卡批量拉取（服务端汇总生成前，用于学生页回填）：并发拉取多页，最多 maxPages 页。
    func fetchCommuteBulk(
        date: String,
        maxPages: Int = 80,
        size: Int = 100,
        token: String
    ) async throws -> (items: [CommuteRecord], total: Int, truncated: Bool) {
        let baseQuery: [String: String] = [
            "orgCode": "WYHJSXY",
            "startTime": "\(date) 00:00:00",
            "endTime": "\(date) 23:59:59"
        ]
        var firstQuery = baseQuery
        firstQuery["current"] = "1"
        firstQuery["size"] = "\(size)"
        let firstData = try await request(
            method: "GET",
            path: "/may/attendance/app/commuteRecord/myRecordPage",
            query: firstQuery,
            token: token
        )
        let firstPage = extractPage(firstData)
        var items = firstPage.records.compactMap { CommuteRecord(json: $0) }
        let total = firstPage.total
        let limit = min(max(1, firstPage.pages), maxPages)
        if limit > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: limit, concurrency: 6) { current in
                var query = baseQuery
                query["current"] = "\(current)"
                query["size"] = "\(size)"
                let data = try await self.request(
                    method: "GET",
                    path: "/may/attendance/app/commuteRecord/myRecordPage",
                    query: query,
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest {
                items.append(contentsOf: pageRecords.compactMap { CommuteRecord(json: $0) })
            }
        }
        return (items, total, firstPage.pages > limit)
    }

    /// WX-10：巡课记录列表（每页 20 条，服务端分页）。
    func fetchClassInspections(page: Int, size: Int = 20, token: String) async throws -> PagedResult<ClassInspectionRecord> {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/classInspection/getAllSubmit",
            query: ["current": "\(page)", "size": "\(size)"],
            token: token
        )
        return pagedResult(data) { ClassInspectionRecord(json: $0) }
    }

    func fetchClassInspectionDetail(id: String, token: String) async throws -> ClassInspectionRecord {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/classInspection/detail",
            query: ["id": id],
            token: token
        )
        guard let item = ClassInspectionRecord(json: data) else {
            throw APIError.decoding("巡课详情为空")
        }
        return item
    }

    /// WX-10：检查报告列表（每页 20 条，服务端分页）。
    func fetchCheckReports(page: Int, size: Int = 20, token: String) async throws -> PagedResult<CheckReportRecord> {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/report/getAllCheckReport",
            query: ["current": "\(page)", "size": "\(size)"],
            token: token
        )
        return pagedResult(data) { CheckReportRecord(json: $0) }
    }

    func fetchCheckReportDetail(id: String, token: String) async throws -> CheckReportRecord {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/report/getCheckReportById",
            query: ["id": id],
            token: token
        )
        guard let item = CheckReportRecord(json: data) else {
            throw APIError.decoding("检查报告详情为空")
        }
        return item
    }

    // MARK: - 数据中心 · 11.8 补充元数据

    func fetchProcessGroups(token: String) async throws -> [ProcessGroupItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/process/getProcessGroups",
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { ProcessGroupItem(json: $0) }
    }

    func fetchProcessFlows(groupId: String, token: String) async throws -> [ProcessFlowItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/process/getProcessByGroup",
            query: ["groupId": groupId, "tenantId": MayConfig.tenantId],
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { ProcessFlowItem(json: $0) }
    }

    func fetchBehaviorRules(token: String) async throws -> [BehaviorRuleItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/studentBehaviorRule/list",
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { BehaviorRuleItem(json: $0) }
    }

    func fetchReportTypes(token: String) async throws -> [ReportTypeItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/type/list",
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { ReportTypeItem(json: $0) }
    }

    func fetchCompanyConfigs(token: String) async throws -> [CompanyConfigItem] {
        let firstData = try await request(
            method: "GET",
            path: "/may/attendance/app/companyConfig/page",
            query: ["current": "1", "size": "100"],
            token: token
        )
        let firstPage = extractPage(firstData)
        var all = firstPage.records
        if firstPage.pages > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: firstPage.pages, concurrency: 4) { current in
                let data = try await self.request(
                    method: "GET",
                    path: "/may/attendance/app/companyConfig/page",
                    query: ["current": "\(current)", "size": "100"],
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest { all.append(contentsOf: pageRecords) }
        }
        return all.compactMap { CompanyConfigItem(json: $0) }
    }

    func fetchSubscribeTemplates(token: String) async throws -> [SubscribeTemplateItem] {
        let listData = try await request(
            method: "GET",
            path: "/may/attendance/app/wxMaSubscribe/templateList",
            token: token
        )
        let countData = try? await request(
            method: "GET",
            path: "/may/attendance/app/wxMaSubscribe/countList",
            query: ["current": "1", "size": "100"],
            token: token
        )
        var remainByTemplate: [String: Int] = [:]
        if let countData {
            let records = countData.arrayValue ?? extractPage(countData).records
            for item in records {
                guard let d = item.objectValue else { continue }
                let tid = d.str("templateId")
                if !tid.isEmpty, let remain = d.optInt("remainCount") {
                    remainByTemplate[tid] = remain
                }
            }
        }
        let array = listData.arrayValue ?? extractPage(listData).records
        return array.compactMap { item -> SubscribeTemplateItem? in
            guard let base = SubscribeTemplateItem(json: item) else { return nil }
            return SubscribeTemplateItem(
                bizType: base.bizType,
                bizName: base.bizName,
                templateId: base.templateId,
                pagePath: base.pagePath,
                remainCount: base.remainCount ?? remainByTemplate[base.templateId]
            )
        }
    }

    func fetchAllClasses(token: String) async throws -> [AllClassItem] {
        let firstData = try await request(
            method: "GET",
            path: "/may/attendance/app/class/getAllClass",
            query: ["current": "1", "size": "200"],
            token: token
        )
        let firstPage = extractPage(firstData)
        var all = firstPage.records
        if firstPage.pages > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: firstPage.pages, concurrency: 4) { current in
                let data = try await self.request(
                    method: "GET",
                    path: "/may/attendance/app/class/getAllClass",
                    query: ["current": "\(current)", "size": "200"],
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest { all.append(contentsOf: pageRecords) }
        }
        return all.compactMap { AllClassItem(json: $0) }
    }

    func fetchTermOptions(token: String) async throws -> [TermOptionItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/studentBehavior/getTermOptions",
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { TermOptionItem(json: $0) }
    }

    func fetchTermScore(term: String, token: String) async throws -> TermScoreItem? {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/studentBehavior/termScore",
            query: ["term": term],
            token: token
        )
        return TermScoreItem(json: data)
    }

    func fetchTermDeductCount(term: String, token: String) async throws -> Int {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/studentBehavior/termDeduct",
            query: ["term": term],
            token: token
        )
        return extractPage(data).total
    }

    func fetchNotices(token: String) async throws -> [NoticeItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/notice/getNoticeList",
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { NoticeItem(json: $0) }
    }

    func fetchRecruits(token: String) async throws -> [RecruitItem] {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/student/client/recruit/list",
            query: ["current": "1", "size": "50"],
            token: token
        )
        let array = data.arrayValue ?? extractPage(data).records
        return array.compactMap { RecruitItem(json: $0) }
    }

    /// 班级考勤统计：按行政班名称查询。
    func fetchClassStats(className: String, token: String) async throws -> ClassStatsResult? {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/classInspection/getClassStats",
            query: ["className": className],
            token: token
        )
        return ClassStatsResult(json: data)
    }

    /// 班级考勤统计：按教学班 ID 查询。
    func fetchTeachingClassStats(teachingClassId: String, token: String) async throws -> ClassStatsResult? {
        let data = try await request(
            method: "GET",
            path: "/may/attendance/app/classInspection/getTeachingClassStats",
            query: ["teachingClassId": teachingClassId],
            token: token
        )
        return ClassStatsResult(json: data)
    }

    // MARK: - 教职工

    func fetchEmployees(token: String, refresh: Bool = false) async throws -> EmployeeFetchResult {
        let cacheKey = "employees|\(TokenStore.tokenTag(token))"
        if !refresh,
           let cached = await MemoryCache.shared.get(cacheKey)?.objectValue,
           let rowsValue = cached["rows"]?.arrayValue {
            let rows = rowsValue.compactMap { Employee(json: $0) }
            let timestamp = cached["fetchedAt"]?.doubleValue ?? Date().timeIntervalSince1970
            return EmployeeFetchResult(rows: rows, fetchedAt: Date(timeIntervalSince1970: timestamp))
        }
        let firstData = try await request(
            method: "GET",
            path: "/may/attendance/app/employees/getEmployeesPage",
            query: ["current": "1", "size": "200"],
            token: token
        )
        let firstPage = extractPage(firstData)
        var all = firstPage.records
        if firstPage.pages > 1 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: firstPage.pages, concurrency: 4) { current in
                let data = try await self.request(
                    method: "GET",
                    path: "/may/attendance/app/employees/getEmployeesPage",
                    query: ["current": "\(current)", "size": "200"],
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest {
                all.append(contentsOf: pageRecords)
            }
        }

        var seen = Set<String>()
        var unique: [JSONValue] = []
        for record in all {
            let object = record.objectValue ?? [:]
            let key = [object.str("iid"), object.str("uid"), object.str("idCard")]
                .first(where: { !$0.isEmpty }) ?? UUID().uuidString
            if seen.insert(key).inserted {
                unique.append(record)
            }
        }

        let fetchedAt = Date()
        let cacheValue: JSONValue = .object([
            "fetchedAt": .double(fetchedAt.timeIntervalSince1970),
            "rows": .array(unique)
        ])
        await MemoryCache.shared.set(cacheKey, value: cacheValue, ttl: 300)
        return EmployeeFetchResult(rows: unique.compactMap { Employee(json: $0) }, fetchedAt: fetchedAt)
    }

    // MARK: - 请假审批

    func fetchLeaves(token: String, refresh: Bool = false) async throws -> [LeaveInstance] {
        let cacheKey = "leaves|\(TokenStore.tokenTag(token))"
        if !refresh, let cached = await MemoryCache.shared.get(cacheKey)?.arrayValue {
            return cached.compactMap { LeaveInstance(json: $0) }
        }
        let baseBody: [String: JSONValue] = [
            "size": .int(100),
            "descs": .string("startTime"),
            "tenantId": .string(MayConfig.tenantId)
        ]
        var firstBody = baseBody
        firstBody["current"] = .int(1)
        let firstData = try await request(
            method: "POST",
            path: "/may/attendance/app/process/queryInitiatedTaskList",
            body: firstBody,
            token: token
        )
        let firstPage = extractPage(firstData)
        var all = firstPage.records
        if firstPage.pages > 1 && firstPage.pages <= 20 {
            let tokenValue = token
            let rest = try await fetchPages(from: 2, to: firstPage.pages, concurrency: 4) { current in
                var body = baseBody
                body["current"] = .int(Int64(current))
                let data = try await self.request(
                    method: "POST",
                    path: "/may/attendance/app/process/queryInitiatedTaskList",
                    body: body,
                    token: tokenValue
                )
                return await self.extractPage(data).records
            }
            for pageRecords in rest {
                all.append(contentsOf: pageRecords)
            }
        }
        await MemoryCache.shared.set(cacheKey, value: .array(all), ttl: 30)
        return all.compactMap { LeaveInstance(json: $0) }
    }

    func fetchNodeShow(flowId: String, processInstanceId: String, token: String) async throws -> [LeaveNode] {
        let data = try await request(
            method: "POST",
            path: "/may/attendance/app/process/formatStartNodeShow",
            body: [
                "flowId": .string(flowId),
                "processInstanceId": .string(processInstanceId),
                "tenantId": .string(MayConfig.tenantId)
            ],
            token: token
        )
        let array: [JSONValue]
        if let list = data.arrayValue {
            array = list
        } else if let list = data["processNodeShowDtoList"]?.arrayValue {
            array = list
        } else if let list = data["nodes"]?.arrayValue {
            array = list
        } else if let list = data["records"]?.arrayValue {
            array = list
        } else {
            array = []
        }
        return array.compactMap { LeaveNode(json: $0) }
    }

    func fetchFormDetail(flowId: String, processInstanceId: String, token: String) async throws -> JSONValue {
        try await request(
            method: "POST",
            path: "/may/attendance/app/process/getFormDetail",
            body: [
                "flowId": .string(flowId),
                "processInstanceId": .string(processInstanceId),
                "tenantId": .string(MayConfig.tenantId)
            ],
            token: token
        )
    }

    /// 单个候选 taskId 的探测请求；不写操作日志（探测结果由 ViewModel 统一记录），不自动重试。
    /// A 方案：用班主任账号只读查询待办，取真实 taskId。
    func fetchTodoTasks(token: String, page: Int, size: Int = 50, startUserType: String = "STUDENT") async throws -> PagedResult<TodoTask> {
        let data = try await request(
            method: "POST",
            path: "/may/attendance/app/process/queryTodoTaskList",
            body: [
                "current": .int(Int64(page)),
                "size": .int(Int64(size)),
                "descs": .string("startTime"),
                "startUserType": .string(startUserType),
                "tenantId": .string(MayConfig.tenantId)
            ],
            token: token
        )
        let pageInfo = extractPage(data)
        return PagedResult(
            items: pageInfo.records.compactMap { TodoTask(json: $0) },
            total: pageInfo.total,
            pages: max(1, pageInfo.pages),
            current: pageInfo.current,
            size: pageInfo.size
        )
    }

    /// 在班主任待办中查找指定流程的 taskId（按页顺序查找，命中即停）。
    func findTodoTask(processInstanceId: String, token: String, maxPages: Int = 10) async throws -> TodoTask? {
        let first = try await fetchTodoTasks(token: token, page: 1)
        if let hit = first.items.first(where: { $0.processInstanceId == processInstanceId }) {
            return hit
        }
        let limit = min(first.pages, max(1, maxPages))
        var page = 2
        while page <= limit {
            let next = try await fetchTodoTasks(token: token, page: page)
            if let hit = next.items.first(where: { $0.processInstanceId == processInstanceId }) {
                return hit
            }
            page += 1
        }
        return nil
    }

    /// 用当前 token 提交 completeTask（A 方案：taskId 来自班主任待办）。
    func completeTask(
        processInstanceId: String,
        taskId: String,
        approveDesc: String,
        token: String
    ) async -> CompleteProbeOutcome {
        let trimmed = approveDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalDesc = trimmed.isEmpty ? "完成审批" : trimmed
        do {
            _ = try await request(
                method: "POST",
                path: "/may/attendance/app/process/completeTask",
                body: [
                    "processInstanceId": .string(processInstanceId),
                    "taskId": .string(taskId),
                    "approveResult": .bool(true),
                    "approveDesc": .string(finalDesc),
                    "tenantId": .string(MayConfig.tenantId)
                ],
                token: token,
                log: false
            )
            return .hit
        } catch let error as APIError {
            switch error {
            case .unauthorized:
                return .unauthorized
            case .business(let code, let message):
                return .business(code, message)
            case .http(let code):
                if code == 401 { return .unauthorized }
                return .business(code, "HTTP \(code)")
            case .network(let message):
                return .network(message)
            default:
                return .network(error.errorDescription ?? "未知错误")
            }
        } catch {
            return .network(error.localizedDescription)
        }
    }

    // MARK: - 图片与健康检查

    func fetchImageData(urlString: String) async throws -> Data {
        let url = try MayConfig.validateImageURL(urlString)
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await imageSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.imageRejected("图片下载失败")
        }
        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? http.mimeType ?? "").lowercased()
        guard contentType.hasPrefix("image/") else {
            throw APIError.imageRejected("非图片响应（Content-Type: \(contentType.isEmpty ? "未知" : contentType)）")
        }
        guard data.count <= MayConfig.maxImageBytes else {
            throw APIError.imageRejected("图片超过 12MB 限制")
        }
        return data
    }

    func checkHealth(token: String) async -> (ok: Bool, message: String) {
        let date = MayConfig.todayString()
        do {
            _ = try await request(
                method: "POST",
                path: "/may/attendance/app/student/page",
                body: [
                    "current": .int(1),
                    "size": .int(1),
                    "startDate": .string(date),
                    "endDate": .string(date)
                ],
                token: token,
                retries: 0
            )
            return (true, "接口连通，token 有效")
        } catch let error as APIError {
            return (false, error.errorDescription ?? "未知错误")
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
