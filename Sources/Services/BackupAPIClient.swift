import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case unauthorized
    case serverMessage(String)
    case invalidResponse
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "主机地址无效"
        case .unauthorized: return "需要访问口令"
        case .serverMessage(let msg): return msg
        case .invalidResponse: return "服务器返回数据异常"
        case .network(let msg): return msg
        }
    }
}

final class BackupAPIClient {
    private let session: URLSession

    init(timeout: TimeInterval = 5.0) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = max(timeout, 8.0)
        cfg.waitsForConnectivity = false
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: cfg)
    }

    func fetchStatus(host: String, port: Int, token: String) async throws -> StatusResponse {
        let url = try makeURL(host: host, port: port, path: "/api/status", query: [])
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "X-Token")
        }

        let (data, response) = try await perform(req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            if let act = try? JSONDecoder().decode(ActionResponse.self, from: data) {
                throw APIError.serverMessage(act.message)
            }
            throw APIError.serverMessage("HTTP \(http.statusCode)")
        }
        return try JSONDecoder().decode(StatusResponse.self, from: data)
    }

    func postAction(host: String, port: Int, token: String, path: String, query: [URLQueryItem] = []) async throws -> ActionResponse {
        var allQuery = query
        allQuery.append(URLQueryItem(name: "source", value: "iPhone App"))
        let url = try makeURL(host: host, port: port, path: path, query: allQuery)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "X-Token")
        }

        let (data, response) = try await perform(req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        if let decoded = try? JSONDecoder().decode(ActionResponse.self, from: data) {
            if decoded.ok {
                return decoded
            }
            throw APIError.serverMessage(decoded.message)
        }
        if (200...299).contains(http.statusCode) {
            return ActionResponse(ok: true, message: "操作成功", authRequired: nil, oldBootId: nil)
        }
        throw APIError.serverMessage("请求失败（HTTP \(http.statusCode)）")
    }

    private func makeURL(host: String, port: Int, path: String, query: [URLQueryItem]) throws -> URL {
        var comps = URLComponents()
        comps.scheme = "http"
        comps.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        comps.port = port
        comps.path = path
        if !query.isEmpty {
            comps.queryItems = query
        }
        guard let url = comps.url else { throw APIError.invalidURL }
        return url
    }

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw APIError.network(error.localizedDescription)
        }
    }
}
