import Foundation

enum QBError: LocalizedError {
    case http(Int, String)
    case loginFailed
    case badResponse

    var errorDescription: String? {
        switch self {
        case .http(let code, let body): "Engine returned HTTP \(code)\(body.isEmpty ? "" : ": \(body)")"
        case .loginFailed: "Could not sign in to the engine."
        case .badResponse: "Unexpected response from the engine."
        }
    }
}

/// Thin client for the qBittorrent Web API (v2).
actor QBClient {
    let baseURL: URL
    private let username: String
    private let password: String
    private let session: URLSession
    private var loggedIn = false

    init(baseURL: URL, username: String, password: String) {
        self.baseURL = baseURL
        self.username = username
        self.password = password
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.httpCookieAcceptPolicy = .always
        session = URLSession(configuration: config)
    }

    // MARK: Plumbing

    func login() async throws {
        var req = URLRequest(url: baseURL.appending(path: "api/v2/auth/login"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.form(["username": username, "password": password])
        let (data, resp) = try await session.data(for: req)
        // 4.x answers 200 "Ok." / 200 "Fails."; newer engines answer 204 on success and 401 on failure.
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              !String(decoding: data, as: UTF8.self).hasPrefix("Fails") else { throw QBError.loginFailed }
        loggedIn = true
    }

    private func send(_ make: () -> URLRequest, retry: Bool = true) async throws -> Data {
        if !loggedIn { try await login() }
        let (data, resp) = try await session.data(for: make())
        guard let http = resp as? HTTPURLResponse else { throw QBError.badResponse }
        if http.statusCode == 403, retry {
            loggedIn = false
            return try await send(make, retry: false)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw QBError.http(http.statusCode, String(decoding: data.prefix(200), as: UTF8.self))
        }
        return data
    }

    private func get(_ path: String, _ query: [String: String] = [:]) async throws -> Data {
        var comps = URLComponents(url: baseURL.appending(path: "api/v2/\(path)"), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        let url = comps.url!
        return try await send { URLRequest(url: url) }
    }

    @discardableResult
    private func post(_ path: String, _ form: [String: String] = [:]) async throws -> Data {
        let url = baseURL.appending(path: "api/v2/\(path)")
        let body = Self.form(form)
        return try await send {
            var r = URLRequest(url: url)
            r.httpMethod = "POST"
            r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            r.httpBody = body
            return r
        }
    }

    private static func form(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return fields.map { k, v in
            "\(k.addingPercentEncoding(withAllowedCharacters: allowed)!)=\(v.addingPercentEncoding(withAllowedCharacters: allowed)!)"
        }.joined(separator: "&").data(using: .utf8)!
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: App

    func version() async throws -> String {
        String(decoding: try await get("app/version"), as: UTF8.self)
    }

    func preferences() async throws -> [String: JSONValue] {
        try decode([String: JSONValue].self, try await get("app/preferences"))
    }

    func setPreferences(_ prefs: [String: JSONValue]) async throws {
        let json = String(decoding: try JSONEncoder().encode(prefs), as: UTF8.self)
        try await post("app/setPreferences", ["json": json])
    }

    func shutdown() async throws {
        try await post("app/shutdown")
    }

    // MARK: Sync

    func mainData(rid: Int) async throws -> MainData {
        try decode(MainData.self, try await get("sync/maindata", ["rid": String(rid)]))
    }

    func peers(hash: String) async throws -> [Peer] {
        let root = try decode([String: JSONValue].self, try await get("sync/torrentPeers", ["hash": hash, "rid": "0"]))
        let dict = root["peers"]?.object ?? [:]
        return dict.map { key, v in
            Peer(id: key,
                 client: v["client"]?.string ?? "",
                 progress: v["progress"]?.double ?? 0,
                 dlSpeed: v["dl_speed"]?.int ?? 0,
                 upSpeed: v["up_speed"]?.int ?? 0,
                 country: v["country_code"]?.string ?? "")
        }.sorted { $0.dlSpeed + $0.upSpeed > $1.dlSpeed + $1.upSpeed }
    }

    // MARK: Torrents

    func properties(hash: String) async throws -> [String: JSONValue] {
        try decode([String: JSONValue].self, try await get("torrents/properties", ["hash": hash]))
    }

    func files(hash: String) async throws -> [TorrentFile] {
        let arr = try decode([JSONValue].self, try await get("torrents/files", ["hash": hash]))
        return arr.enumerated().map { i, v in
            TorrentFile(id: Int(v["index"]?.int ?? Int64(i)),
                        name: v["name"]?.string ?? "",
                        size: v["size"]?.int ?? 0,
                        progress: v["progress"]?.double ?? 0,
                        priority: Int(v["priority"]?.int ?? 1))
        }
    }

    func trackers(hash: String) async throws -> [Tracker] {
        let arr = try decode([JSONValue].self, try await get("torrents/trackers", ["hash": hash]))
        return arr.map { v in
            Tracker(url: v["url"]?.string ?? "",
                    status: Int(v["status"]?.int ?? 0),
                    message: v["msg"]?.string ?? "",
                    seeds: Int(v["num_seeds"]?.int ?? -1),
                    peers: Int(v["num_peers"]?.int ?? -1))
        }
    }

    /// qBittorrent 5 renamed pause/resume to stop/start; fall back for 4.x engines.
    func stop(_ hashes: [String]) async throws {
        let h = hashes.joined(separator: "|")
        do { try await post("torrents/stop", ["hashes": h]) }
        catch QBError.http(404, _) { try await post("torrents/pause", ["hashes": h]) }
    }

    func start(_ hashes: [String]) async throws {
        let h = hashes.joined(separator: "|")
        do { try await post("torrents/start", ["hashes": h]) }
        catch QBError.http(404, _) { try await post("torrents/resume", ["hashes": h]) }
    }

    func delete(_ hashes: [String], deleteFiles: Bool) async throws {
        try await post("torrents/delete", ["hashes": hashes.joined(separator: "|"), "deleteFiles": deleteFiles ? "true" : "false"])
    }

    func setCategory(_ hashes: [String], category: String) async throws {
        try await post("torrents/setCategory", ["hashes": hashes.joined(separator: "|"), "category": category])
    }

    func setFilePriority(hash: String, ids: [Int], priority: Int) async throws {
        try await post("torrents/filePrio", ["hash": hash, "id": ids.map(String.init).joined(separator: "|"), "priority": String(priority)])
    }

    func add(magnets: [String], files: [URL], savePath: String?, category: String?, stopped: Bool) async throws {
        let boundary = "BT-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        if !magnets.isEmpty { field("urls", magnets.joined(separator: "\n")) }
        for file in files {
            let data = try Data(contentsOf: file)
            let name = file.lastPathComponent.replacingOccurrences(of: "\"", with: "")
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"torrents\"; filename=\"\(name)\"\r\nContent-Type: application/x-bittorrent\r\n\r\n".data(using: .utf8)!)
            body.append(data)
            body.append("\r\n".data(using: .utf8)!)
        }
        if let savePath, !savePath.isEmpty { field("savepath", savePath) }
        if let category, !category.isEmpty { field("category", category) }
        field("stopped", stopped ? "true" : "false")
        field("paused", stopped ? "true" : "false")  // 4.x name
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        let url = baseURL.appending(path: "api/v2/torrents/add")
        let payload = body
        let data = try await send {
            var r = URLRequest(url: url)
            r.httpMethod = "POST"
            r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            r.httpBody = payload
            return r
        }
        if String(decoding: data, as: UTF8.self).hasPrefix("Fails") {
            throw QBError.http(415, "The engine could not add that torrent.")
        }
    }
}
