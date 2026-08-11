//
//  TeenRootView.swift
//  KidsChores
//
//  iPhone-teen IA (ios-prd §4.1): Today / Week / Wallet. No Inbox tab — teens
//  never see approvals. (Note: an own-device teen login isn't wired server-side
//  yet — API §5 — so in v1 this surface is reached via shared-device mode.)
//

import SwiftUI

/// The teen's top-level tabs (used for programmatic selection on a deep link).
private enum TeenTab: Hashable { case today, week, wallet, switchProfile }

struct TeenRootView: View {
    @Environment(AppSession.self) private var session
    let memberID: String
    /// Non-nil only on a shared device — enables the "Switch Profile" tab (§4.4).
    var profileName: String? = nil
    var onSwitchProfile: (() -> Void)? = nil

    @State private var selection: TeenTab = .today
    /// Task instance to open in Today from a tapped notification. Changing it
    /// re-identifies the Today tab so the selection takes effect even when the
    /// tab is already on screen.
    @State private var deepLinkedTaskID: String?

    var body: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "checklist", value: .today) {
                TodayView(memberID: memberID,
                          taskService: session.api,
                          walletService: session.api,
                          definitionCache: session.definitionCache,
                          outbox: session.outbox,
                          taskCache: session.taskCache,
                          initialTaskID: deepLinkedTaskID)
                    .id(deepLinkedTaskID)
            }
            Tab("Week", systemImage: "calendar", value: .week) {
                WeekView(memberID: memberID,
                         taskService: session.api,
                         definitionCache: session.definitionCache,
                         outbox: session.outbox,
                         taskCache: session.taskCache)
            }
            Tab("Wallet", systemImage: "star.circle", value: .wallet) {
                WalletView(memberID: memberID, walletService: session.api)
            }
            if let onSwitchProfile {
                Tab("Switch", systemImage: "person.crop.circle.badge.xmark", value: .switchProfile) {
                    SwitchProfileView(profileName: profileName ?? "this profile",
                                      onSwitch: onSwitchProfile)
                }
            }
        }
        .onAppear { routeDeepLink() }
        .onChange(of: session.pendingDeepLink) { routeDeepLink() }
    }

    /// Teens have no Inbox, so every notification lands on Today; a `.task`
    /// additionally opens that task's detail.
    private func routeDeepLink() {
        guard let link = session.pendingDeepLink else { return }
        if case let .task(id) = link { deepLinkedTaskID = id }
        selection = .today
        session.clearDeepLink()
    }
}

/// The "Switch Profile" tab on a shared device — always reachable from the tab
/// bar so siblings can hand the device off quickly (ios-prd §4.4).
private struct SwitchProfileView: View {
    let profileName: String
    let onSwitch: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                Text("Signed in as \(profileName)")
                    .font(.headline)
                Button {
                    onSwitch()
                } label: {
                    Label("Switch Profile", systemImage: "arrow.left.arrow.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 40)
                Spacer()
            }
            .navigationTitle("Profile")
        }
    }
}

/// Temporary scaffold screen so the IA is navigable before features are built.
struct PlaceholderScreen: View {
    let title: String
    let note: String

    var body: some View {
        NavigationStack {
            EmptyStateView(icon: "hammer",
                           headline: title,
                           subline: note,
                           kind: .neutral)
                .navigationTitle(title)
        }
    }
}
