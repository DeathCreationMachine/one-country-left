import Foundation
import AuthenticationServices
import Security
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Optional accounts. Guest play is the default and stays fully available;
/// signing in only links this device's identity to an account so picks and
/// streak identity survive a reinstall or a new phone. Nothing about
/// voting changes: one vote and one guess per day for everyone.
enum AuthConfig {
    // 599140635102-s9ej36rsdjtmqqkfshl5sci7egr9d1jr.apps.googleusercontent.com: create an iOS OAuth client for
    // bundle com.abdulrahman.onecountryleft in Google Cloud Console, paste
    // its client ID here, put the reversed client ID in Info.plist
    // (CFBundleURLTypes), and add both iOS + web client IDs to the
    // backend GOOGLE_CLIENT_IDS var. Until then the Google button reports
    // that Google sign-in is not set up yet; Apple and email still work.
    static let googleIOSClientID = "599140635102-s9ej36rsdjtmqqkfshl5sci7egr9d1jr.apps.googleusercontent.com"

    static var googleConfigured: Bool {
        !googleIOSClientID.hasPrefix("TODO")
    }
}

struct AccountUser: Codable, Equatable {
    let id: String
    let email: String?
    let displayName: String?
    let providers: [String]
    let linkedDevices: Int
    let createdAt: String

    var label: String {
        if let displayName, !displayName.isEmpty { return displayName }
        if let email, !email.isEmpty { return email }
        return "Signed in"
    }
}

private struct AuthResponse: Decodable {
    let ok: Bool
    let token: String?
    let user: AccountUser?
}

private struct AuthErrorBody: Decodable {
    let error: String?
}

enum AuthError: LocalizedError {
    case server(String)
    case network
    case googleNotConfigured
    case cancelled

    var errorDescription: String? {
        switch self {
        case .server(let code):
            switch code {
            case "invalid_credentials":
                return "Email or password is incorrect."
            case "email_already_registered":
                return "That email already has an account. Sign in instead."
            case "invalid_email_or_password":
                return "Enter a valid email and a password of at least 8 characters."
            case "rate_limited":
                return "Too many attempts. Wait a minute and try again."
            case "google_not_configured":
                return "Google sign-in is not set up yet."
            case "unauthorized":
                return "Your session expired. Sign in again."
            default:
                return "Sign-in failed. Try again in a moment."
            }
        case .network:
            return "Could not reach the server. Check your connection."
        case .googleNotConfigured:
            return "Google sign-in is not set up yet."
        case .cancelled:
            return nil
        }
    }
}

/// Session token storage in the Keychain (survives reinstall on the same
/// Apple ID keychain, unlike the guest device id in UserDefaults).
enum KeychainStore {
    private static let service = "com.abdulrahman.onecountryleft.auth"
    private static let account = "session-token"

    static func save(_ token: String) {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var user: AccountUser?
    @Published private(set) var isWorking = false
    @Published var message: String?

    private(set) var sessionToken: String?
    private let session: URLSession

    var isSignedIn: Bool { user != nil }

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
        sessionToken = KeychainStore.load()
        if sessionToken != nil {
            Task { await refreshMe() }
        }
    }

    // MARK: - Sign-in methods

    /// Called from the SignInWithAppleButton completion.
    func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if let authError = error as? ASAuthorizationError,
               authError.code == .canceled {
                return
            }
            message = "Apple sign-in failed. Try again."
        case .success(let authorization):
            guard let credential =
                    authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8)
            else {
                message = "Apple sign-in failed. Try again."
                return
            }
            var displayName: String?
            if let name = credential.fullName {
                let parts = [name.givenName, name.familyName]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                if !parts.isEmpty { displayName = parts.joined(separator: " ") }
            }
            var body: [String: Any] = [
                "identityToken": identityToken,
                "device": DeviceIdentity.id,
            ]
            if let displayName { body["displayName"] = displayName }
            Task {
                await perform { try await self.post("/auth/apple", body: body) }
            }
        }
    }

    func signInWithGoogle() {
        guard AuthConfig.googleConfigured else {
            message = AuthError.googleNotConfigured.errorDescription
            return
        }
        #if canImport(GoogleSignIn) && canImport(UIKit)
        guard let root = Self.rootViewController() else {
            message = "Google sign-in failed. Try again."
            return
        }
        isWorking = true
        GIDSignIn.sharedInstance.configuration =
            GIDConfiguration(clientID: AuthConfig.googleIOSClientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: root) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                self.isWorking = false
                if let error {
                    let nsError = error as NSError
                    if nsError.code != GIDSignInError.canceled.rawValue {
                        self.message = "Google sign-in failed. Try again."
                    }
                    return
                }
                guard let idToken = result?.user.idToken?.tokenString else {
                    self.message = "Google sign-in failed. Try again."
                    return
                }
                var body: [String: Any] = [
                    "idToken": idToken,
                    "device": DeviceIdentity.id,
                ]
                if let name = result?.user.profile?.name {
                    body["displayName"] = name
                }
                await self.perform {
                    try await self.post("/auth/google", body: body)
                }
            }
        }
        #else
        message = AuthError.googleNotConfigured.errorDescription
        #endif
    }

    func register(email: String, password: String) async {
        await perform {
            try await post("/auth/email/register", body: [
                "email": email, "password": password, "device": DeviceIdentity.id,
            ])
        }
    }

    func login(email: String, password: String) async {
        await perform {
            try await post("/auth/email/login", body: [
                "email": email, "password": password, "device": DeviceIdentity.id,
            ])
        }
    }

    func signOut() {
        let token = sessionToken
        clearLocalSession()
        #if canImport(GoogleSignIn)
        GIDSignIn.sharedInstance.signOut()
        #endif
        if let token {
            Task { _ = try? await request("/auth/logout", method: "POST",
                                           body: [:], token: token) }
        }
    }

    /// Apple-required in-app account deletion.
    func deleteAccount() async -> Bool {
        guard let token = sessionToken else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await request("/auth/me", method: "DELETE", body: nil, token: token)
            clearLocalSession()
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            return true
        } catch let error as AuthError {
            message = error.errorDescription
            return false
        } catch {
            message = AuthError.network.errorDescription
            return false
        }
    }

    func refreshMe() async {
        guard let token = sessionToken else { return }
        do {
            let response = try await request("/auth/me", method: "GET",
                                             body: nil, token: token)
            user = response.user
        } catch AuthError.server(let code) where code == "unauthorized" {
            clearLocalSession()
        } catch {
            // Offline: keep the cached signed-in state unknown rather than
            // signing the player out. user stays nil until reachable.
        }
    }

    // MARK: - Plumbing

    private func clearLocalSession() {
        sessionToken = nil
        user = nil
        KeychainStore.clear()
    }

    private func perform(_ action: () async throws -> AuthResponse) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let response = try await action()
            if let token = response.token {
                sessionToken = token
                KeychainStore.save(token)
            }
            user = response.user
            message = nil
        } catch let error as AuthError {
            message = error.errorDescription
        } catch {
            message = AuthError.network.errorDescription
        }
    }

    private func post(_ path: String, body: [String: Any]) async throws -> AuthResponse {
        try await request(path, method: "POST", body: body, token: nil)
    }

    private func request(_ path: String, method: String,
                         body: [String: Any]?, token: String?) async throws -> AuthResponse {
        guard let url = URL(string: APIConfig.baseURL + path) else {
            throw AuthError.network
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw AuthError.network
        }
        guard let http = response as? HTTPURLResponse else { throw AuthError.network }
        guard (200...299).contains(http.statusCode) else {
            let code = (try? JSONDecoder().decode(AuthErrorBody.self, from: data))?.error
            throw AuthError.server(code ?? "http_\(http.statusCode)")
        }
        return try JSONDecoder().decode(AuthResponse.self, from: data)
    }

    #if canImport(UIKit)
    private static func rootViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController
    }
    #endif
}
