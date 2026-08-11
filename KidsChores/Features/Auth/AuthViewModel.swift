//
//  AuthViewModel.swift
//  KidsChores
//
//  Drives email/password login + registration and Sign in with Apple. Keeps
//  auth logic out of the view (SRP) and depends only on `AuthService` (DIP).
//

import Foundation
import AuthenticationServices

@MainActor
@Observable
final class AuthViewModel {
    enum Mode: String, CaseIterable {
        case login = "Log In"
        case register = "Create Account"
    }

    var mode: Mode = .login
    var email = ""
    var password = ""
    var displayName = ""

    private(set) var isSubmitting = false
    private(set) var errorMessage: String?

    private let service: AuthService
    /// Called with the fresh tokens and the account email on success.
    private let onSignedIn: (AuthTokens, String) -> Void

    init(service: AuthService, onSignedIn: @escaping (AuthTokens, String) -> Void) {
        self.service = service
        self.onSignedIn = onSignedIn
    }

    // MARK: - Validation

    private var isEmailValid: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") && trimmed.contains(".") && trimmed.count >= 5
    }

    private var isPasswordValid: Bool { password.count >= 8 }

    private var isNameValid: Bool {
        mode == .login || !displayName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var canSubmit: Bool {
        !isSubmitting && isEmailValid && isPasswordValid && isNameValid
    }

    // MARK: - Submit

    func submit() async {
        guard canSubmit else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let cleanEmail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            let tokens: AuthTokens
            switch mode {
            case .login:
                tokens = try await service.login(
                    EmailLoginRequest(email: cleanEmail, password: password))
            case .register:
                tokens = try await service.register(
                    EmailRegisterRequest(
                        email: cleanEmail,
                        password: password,
                        displayName: displayName.trimmingCharacters(in: .whitespaces)))
            }
            onSignedIn(tokens, cleanEmail)
        } catch let error as APIError {
            errorMessage = Self.message(for: error)
        } catch {
            errorMessage = "Something went wrong. Please try again."
        }
    }

    func toggleMode() {
        mode = (mode == .login) ? .register : .login
        errorMessage = nil
    }

    // MARK: - Sign in with Apple

    func configureAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName, .email]
    }

    func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case let .success(authorization):
            Task { await exchangeApple(authorization) }
        case let .failure(error):
            // A user cancel isn't worth surfacing as an error.
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = "Sign in couldn't complete. Please try again."
        }
    }

    private func exchangeApple(_ authorization: ASAuthorization) async {
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let identityToken = String(data: tokenData, encoding: .utf8)
        else {
            errorMessage = "Sign in couldn't complete. Please try again."
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let displayName = Self.appleDisplayName(from: credential)
        do {
            let tokens = try await service.signInWithApple(
                AppleSignInRequest(identityToken: identityToken, displayName: displayName))
            onSignedIn(tokens, credential.email ?? "")
        } catch let error as APIError {
            errorMessage = Self.appleMessage(for: error)
        } catch {
            errorMessage = "Something went wrong. Please try again."
        }
    }

    /// Apple failures shouldn't reuse the email-login wording. A 401 here means
    /// the backend rejected the identity token (usually an audience/bundle-id
    /// config mismatch), not a wrong password.
    private static func appleMessage(for error: APIError) -> String {
        switch error {
        case .unauthorized, .unprocessable:
            return "Apple sign-in was rejected by the server. Please try again or use email."
        case .rateLimited:
            return "Too many attempts. Please wait a moment and try again."
        case .transport:
            return "Couldn't reach the server. Check your connection and try again."
        case .forbidden, .notFound, .server, .decoding:
            return "Something went wrong with Apple sign-in. Please try again."
        }
    }

    /// Apple only provides `fullName` on the *first* authorization; the backend
    /// only uses `display_name` the first time this Apple ID is seen anyway.
    private static func appleDisplayName(from credential: ASAuthorizationAppleIDCredential) -> String {
        if let name = credential.fullName {
            let formatted = PersonNameComponentsFormatter().string(from: name)
            if !formatted.isEmpty { return formatted }
        }
        return "Parent"
    }

    private static func message(for error: APIError) -> String {
        switch error {
        case .unauthorized:
            return "Incorrect email or password."
        case .unprocessable(let detail):
            return detail ?? "Please check your details and try again."
        case .rateLimited:
            return "Too many attempts. Please wait a moment and try again."
        case .transport:
            return "Couldn't reach the server. Check your connection and try again."
        case .forbidden, .notFound, .server, .decoding:
            return "Something went wrong. Please try again."
        }
    }
}
