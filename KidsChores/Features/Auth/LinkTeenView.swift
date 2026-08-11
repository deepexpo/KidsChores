//
//  LinkTeenView.swift
//  KidsChores
//
//  Teen-side of device linking (ios-prd §5). A teen who was set up by a parent
//  on a shared device claims their own phone: they enter the parent-issued
//  6-digit code plus an email + password they choose. `POST /v1/auth/link`
//  attaches those credentials to their *existing* profile and returns a session
//  — same points, same history, now on their own device.
//

import SwiftUI

struct LinkTeenView: View {
    let service: AuthService
    /// Called with the session tokens + chosen email on success.
    let onLinked: (AuthTokens, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        code.count == 6 && email.contains("@") && password.count >= 8 && !isSubmitting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .onChange(of: code) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            code = String(digits.prefix(6))
                        }
                } header: {
                    Text("Code from your parent")
                } footer: {
                    Text("Ask a parent to open your profile and tap “Link phone.”")
                }

                Section {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password (8+ characters)", text: $password)
                        .textContentType(.newPassword)
                } header: {
                    Text("Choose your login")
                } footer: {
                    Text("You'll use this email and password to sign in on this phone from now on.")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        Group {
                            if isSubmitting { ProgressView() }
                            else { Text("Link My Phone").frame(maxWidth: .infinity) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("I Have a Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func submit() async {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let tokens = try await service.link(
                LinkRequest(code: code, email: email.trimmingCharacters(in: .whitespaces), password: password))
            onLinked(tokens, email.trimmingCharacters(in: .whitespaces))
            dismiss()
        } catch let error as APIError {
            errorMessage = Self.message(for: error)
        } catch {
            errorMessage = "Something went wrong. Please try again."
        }
    }

    private static func message(for error: APIError) -> String {
        switch error {
        case .notFound:
            return "That code is invalid or has expired. Ask a parent for a new one."
        case .server(409, let detail):
            return detail ?? "That email is already in use, or this profile is already linked."
        case .rateLimited:
            return "Too many attempts. Please wait a moment and try again."
        case .unprocessable(let detail):
            return detail ?? "Please check the code, email, and password."
        case .transport:
            return "Couldn't reach the server. Check your connection and try again."
        default:
            return "Couldn't link your phone. Please try again."
        }
    }
}
