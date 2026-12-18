import Foundation

/// Configuration for the real backend (Cloudflare Worker, see backend/).
enum APIConfig {
    /// Live backend, deployed 2026-12-15 (season Day 1 = 2026-12-16 UTC).
    static let baseURL = "https://one-country-left-api.abdulrahman-apps.workers.dev"

    static var isConfigured: Bool { !baseURL.contains("<account>") }
}

/// Anonymous per-install device identity. The server only ever stores a
/// salted hash of this. UserDefaults is fine for v1; moving it to the
/// Keychain (so it survives reinstall) is the documented hardening step.
enum DeviceIdentity {
    static var id: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: "ocl.deviceID") {
            return existing
        }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: "ocl.deviceID")
        return fresh
    }
}

// MARK: - Wire models (mirror backend/src/index.js)

struct RemoteTally: Codable, Hashable {
    let country: String
    let votes: Int
}

struct RemoteReveal: Codable, Hashable {
    let day: Int
    let eliminated: String? // nil = zero-vote day, nobody went out
    let topFive: [RemoteTally]
    let totalVotes: Int
    let guessCorrectPercent: Int

    var asRevealResult: RevealResult {
        RevealResult(
            day: day,
            eliminatedID: eliminated,
            topFive: topFive.map { VoteTally(countryID: $0.country, votes: $0.votes) },
            totalVotes: totalVotes,
            guessCorrectPercent: guessCorrectPercent
        )
    }
}

struct RemoteElimination: Codable, Hashable {
    let day: Int
    let country: String
}

struct RemoteFeedItem: Codable, Hashable {
    let from: String // ISO code, or "??" if origin unknown
    /// Vote targets are secret until reveal; the backend omits this.
    /// Optional so older cached payloads still decode.
    let target: String?
    let at: String // ISO-8601
}

struct RemoteState: Codable {
    let seasonStart: String
    let day: Int
    let countriesLeft: Int
    let eliminated: [RemoteElimination]
    let votesToday: Int
    let onlineNow: Int
    let revealAt: String
    let yesterday: RemoteReveal?
    let history: [RemoteReveal]
    let myVote: String?
    let myGuess: String?
    let feed: [RemoteFeedItem]
    let votingOpen: Bool
    let winner: String?
}

private struct PickRequest: Encodable {
    let device: String
    let country: String
}

private struct HeartbeatRequest: Encodable {
    let device: String
}

struct VoteResponse: Decodable {
    let ok: Bool
    let day: Int
    let myVote: String
    let votesToday: Int
}

struct GuessResponse: Decodable {
    let ok: Bool
    let day: Int
    let myGuess: String
}

enum RemoteError: Error {
    case notConfigured
    case http(Int)
}

/// Thin async client for the Worker API. All methods throw on any failure;
/// GameStore decides what the UI shows when the server is unreachable.
final class RemoteGameService {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        session = URLSession(configuration: config)
    }

    private func url(_ path: String) throws -> URL {
        guard APIConfig.isConfigured, let url = URL(string: APIConfig.baseURL + path) else {
            throw RemoteError.notConfigured
        }
        return url
    }

    func fetchState() async throws -> RemoteState {
        let endpoint = try url("/state?device=" + DeviceIdentity.id)
        let (data, response) = try await session.data(from: endpoint)
        try check(response)
        return try JSONDecoder().decode(RemoteState.self, from: data)
    }

    func postVote(countryID: String) async throws -> VoteResponse {
        let data = try await post("/vote", body: PickRequest(device: DeviceIdentity.id, country: countryID))
        return try JSONDecoder().decode(VoteResponse.self, from: data)
    }

    func postGuess(countryID: String) async throws -> GuessResponse {
        let data = try await post("/guess", body: PickRequest(device: DeviceIdentity.id, country: countryID))
        return try JSONDecoder().decode(GuessResponse.self, from: data)
    }

    func postHeartbeat() async throws {
        _ = try await post("/heartbeat", body: HeartbeatRequest(device: DeviceIdentity.id))
    }

    private func post<T: Encodable>(_ path: String, body: T) async throws -> Data {
        var request = URLRequest(url: try url(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Optional account: when signed in, the server links this device
        // to the account. Guests send no header and play exactly as before.
        if let token = KeychainStore.load() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        try check(response)
        return data
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw RemoteError.http(-1) }
        guard (200...299).contains(http.statusCode) else {
            throw RemoteError.http(http.statusCode)
        }
    }
}
