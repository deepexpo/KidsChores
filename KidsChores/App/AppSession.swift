//
//  AppSession.swift
//  KidsChores
//
//  Observable session state. Holds the current phase and drives the top-level
//  navigation branch (RootView). Restores any persisted session at launch.
//

import Foundation
import Observation
import UIKit
import UserNotifications
import os

extension Notification.Name {
    /// Posted by `TokenProvider` when a refresh is permanently rejected — the
    /// session can no longer be renewed and the UI must return to sign-in.
    static let sessionExpired = Notification.Name("KidsChoresSessionExpired")
}

/// The top-level app state the UI branches on.
enum SessionPhase: Equatable {
    case loading
    case signedOut
    /// Signed in. `role` decides teen vs. parent experience (API §1.1).
    case signedIn(role: MemberRole, memberID: String, householdID: String)
}

@MainActor
@Observable
final class AppSession {
    private(set) var phase: SessionPhase = .loading

    private let container: AppContainer

    /// Shared teen-side services. Built once so the definition cache and the
    /// outbox are the same instances across Today/Week.
    let definitionCache: DefinitionCache
    let outbox: Outbox
    let taskCache: TaskCache

    // MARK: - Shared-device (family device) state

    private let defaults = UserDefaults.standard
    private let familyDeviceKey = "familyDeviceMode"

    /// When true and signed in as a parent, the device shows the teen
    /// profile-picker instead of the parent management surface (ios-prd §4.4).
    var isFamilyDevice: Bool {
        didSet { defaults.set(isFamilyDevice, forKey: familyDeviceKey) }
    }
    /// The teen profile currently unlocked on a shared device (in-memory only —
    /// re-picked on each launch).
    private(set) var activeTeen: Member?

    init(container: AppContainer) {
        self.container = container
        self.definitionCache = DefinitionCache(service: container.api)
        self.outbox = Outbox(container: container.modelContainer, taskService: container.api)
        self.taskCache = TaskCache(container: container.modelContainer)
        self.isFamilyDevice = defaults.bool(forKey: familyDeviceKey)

        // Return to sign-in if the session can no longer be refreshed.
        NotificationCenter.default.addObserver(
            forName: .sessionExpired, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.signOut() }
        }
        // APNs device token arrived → register it with the backend.
        NotificationCenter.default.addObserver(
            forName: .pushTokenReceived, object: nil, queue: .main
        ) { [weak self] note in
            guard let token = note.userInfo?["token"] as? String else { return }
            MainActor.assumeIsolated { self?.registerPushToken(token) }
        }
        // Notification tapped → stash the destination for the root views to route to.
        NotificationCenter.default.addObserver(
            forName: .pushTapped, object: nil, queue: .main
        ) { [weak self] note in
            guard let userInfo = note.userInfo, let link = DeepLink(userInfo: userInfo) else { return }
            MainActor.assumeIsolated { self?.pendingDeepLink = link }
        }
    }

    /// The service surface features draw from.
    var api: KidsChoresAPI { container.api }
    var pinStore: PINStore { container.pinStore }

    // MARK: - Deep linking (notification taps)

    /// Destination from a tapped notification, awaiting the root views. Set by
    /// the `.pushTapped` observer; each root view reads it (`onAppear` for a cold
    /// launch, `onChange` while running), routes, then calls `clearDeepLink()`.
    private(set) var pendingDeepLink: DeepLink?

    func clearDeepLink() { pendingDeepLink = nil }

    // MARK: - Account

    private let accountEmailKey = "accountEmail"
    /// The signed-in parent's email, remembered at sign-in for display on the
    /// Account screen (the auth response doesn't include it).
    var accountEmail: String? { defaults.string(forKey: accountEmailKey) }
    func rememberAccountEmail(_ email: String) { defaults.set(email, forKey: accountEmailKey) }

    // MARK: - Parent passcode (gates leaving family-device mode)

    /// Reserved Keychain account for the parent's device passcode. Stored via
    /// the same PIN store; not a member id, so it can't collide with a teen PIN.
    private let parentPasscodeAccount = "__kidschores_parent_passcode__"

    var hasParentPasscode: Bool { pinStore.pin(for: parentPasscodeAccount) != nil }

    func setParentPasscode(_ code: String) {
        pinStore.setPIN(code, for: parentPasscodeAccount)
    }

    func verifyParentPasscode(_ code: String) -> Bool {
        pinStore.pin(for: parentPasscodeAccount) == code
    }

    // MARK: - Shared-device actions

    /// Enter family-device mode, reusing the already-set parent passcode.
    func enableFamilyDevice() {
        isFamilyDevice = true
        activeTeen = nil
    }

    /// Enter family-device mode, setting the parent passcode required to leave
    /// it. Only needed the first time (when no passcode exists yet).
    func enableFamilyDevice(passcode: String) {
        setParentPasscode(passcode)
        enableFamilyDevice()
    }

    func disableFamilyDevice() { isFamilyDevice = false; activeTeen = nil }
    func selectTeen(_ member: Member) { activeTeen = member }
    func switchProfile() { activeTeen = nil }

    // MARK: - Household timezone

    /// The household's timezone — every "today"/due-time display must use this,
    /// not the device timezone (API reference: "never assume device tz ==
    /// household tz"). Loaded after sign-in; defaults to the device tz until then.
    private(set) var householdTimeZone: TimeZone = .current

    /// Fetch the household's timezone. Reactive: views reading the
    /// `\.householdTimeZone` environment re-render once it lands.
    func loadHouseholdContext() async {
        do {
            let household = try await api.household()
            if let tz = TimeZone(identifier: household.timezone) { householdTimeZone = tz }
        } catch APIError.notFound, APIError.unauthorized {
            // The household this token belongs to no longer exists (e.g. the
            // backend data was reset during testing). The local token is stale —
            // clear the session and return to sign-in rather than sitting on an
            // authenticated screen that silently fails every request.
            pushLog.error("Household fetch rejected (stale session) — signing out.")
            signOut()
        } catch {
            // Transient (offline / server error) — keep the current timezone and
            // let a later refresh retry.
        }
    }

    // MARK: - Push notifications

    /// Ask for notification permission and register for remote notifications.
    /// The APNs token arrives via `.pushTokenReceived` → `registerPushToken`.
    func registerForPushNotifications() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            let settings = await center.notificationSettings()
            pushLog.notice("Authorization granted=\(granted, privacy: .public), status=\(settings.authorizationStatus.rawValue, privacy: .public)")
            guard granted else {
                pushLog.error("Notifications NOT authorized — enable them in Settings › KidsChores › Notifications.")
                return
            }
        } catch {
            pushLog.error("requestAuthorization threw: \(error.localizedDescription, privacy: .public)")
            return
        }
        pushLog.notice("Calling registerForRemoteNotifications()…")
        UIApplication.shared.registerForRemoteNotifications()
    }

    private func registerPushToken(_ token: String) {
        Task {
            do {
                try await api.updatePushToken(token)
                pushLog.notice("Push token registered with backend OK.")
            } catch {
                pushLog.error("Failed to register push token with backend: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Session lifecycle

    /// Restore a persisted session, if any. Call once at launch.
    func restore() {
        if let tokens = container.tokenStore.read() {
            phase = .signedIn(role: tokens.role, memberID: tokens.memberID, householdID: tokens.householdID)
            Task { await loadHouseholdContext() }
            Task { await registerForPushNotifications() }
        } else {
            phase = .signedOut
        }
    }

    /// Persist a fresh sign-in and flip into the signed-in experience.
    func didSignIn(_ tokens: AuthTokens) {
        container.tokenStore.save(tokens)
        phase = .signedIn(role: tokens.role, memberID: tokens.memberID, householdID: tokens.householdID)
        Task { await loadHouseholdContext() }
        Task { await registerForPushNotifications() }
    }

    func signOut() {
        // Idempotent. The global 401 interceptor can fire `.sessionExpired`
        // repeatedly (including from the push-token unregister call below, which
        // itself 401s on a dead session) — bail if we've already signed out so we
        // don't loop.
        guard phase != .signedOut else { return }
        activeTeen = nil
        householdTimeZone = .current
        phase = .signedOut
        // Best-effort: unregister the push token while it's still valid, then
        // clear the stored session.
        Task {
            try? await api.updatePushToken(nil)
            container.tokenStore.clear()
            defaults.removeObject(forKey: accountEmailKey)
        }
    }
}
