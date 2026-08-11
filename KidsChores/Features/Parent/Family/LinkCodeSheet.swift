//
//  LinkCodeSheet.swift
//  KidsChores
//
//  Parent-side of teen device linking: generates a single-use 6-digit code the
//  teen redeems on their own phone ("I have a code") to attach a real login to
//  their existing profile. Deliver the code out-of-band (read/text it).
//

import SwiftUI

struct LinkCodeSheet: View {
    let memberName: String
    let memberID: String
    let service: HouseholdService

    @Environment(\.dismiss) private var dismiss
    @State private var state: LoadState = .loading

    private enum LoadState: Equatable {
        case loading
        case loaded(code: String, expiresAt: Date)
        case failed(String)
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Link \(memberName)'s Phone")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
                .task { await load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView("Generating code…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyStateView(icon: "exclamationmark.triangle", headline: "Couldn't create a code",
                           subline: message, kind: .error,
                           actionTitle: "Try Again", action: { Task { await load() } })
        case let .loaded(code, expiresAt):
            codeView(code: code, expiresAt: expiresAt)
        }
    }

    private func codeView(code: String, expiresAt: Date) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "iphone.and.arrow.forward")
                .font(.system(size: 44)).foregroundStyle(.tint)
            Text(spaced(code))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .tracking(4)
                .textSelection(.enabled)
            Text("Expires \(expiresAt, format: .relative(presentation: .named))")
                .font(.footnote).foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label("On \(memberName)'s phone, open KidsChores and tap **\"I have a code.\"**",
                      systemImage: "1.circle")
                Label("Enter this code, then an email + password they choose.",
                      systemImage: "2.circle")
                Label("They're signed in to their own profile — same points, same history.",
                      systemImage: "3.circle")
            }
            .font(.subheadline)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
    }

    /// "482913" → "482 913" for readability.
    private func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        let mid = code.index(code.startIndex, offsetBy: 3)
        return "\(code[..<mid]) \(code[mid...])"
    }

    private func load() async {
        state = .loading
        do {
            let response = try await service.generateLinkCode(memberID: memberID)
            state = .loaded(code: response.code, expiresAt: response.expiresAt)
        } catch let error as APIError {
            state = .failed(Self.message(for: error, name: memberName))
        } catch {
            state = .failed("Something went wrong. Please try again.")
        }
    }

    private static func message(for error: APIError, name: String) -> String {
        switch error {
        case .server(409, _):
            return "\(name) already has their own login — no code needed."
        case .unprocessable:
            return "This profile can't be linked."
        case .transport:
            return "Couldn't reach the server. Check your connection and try again."
        default:
            return "Couldn't create a code. Please try again."
        }
    }
}
