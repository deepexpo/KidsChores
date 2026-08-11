//
//  PushNotifications.swift
//  KidsChores
//
//  APNs registration plumbing. The SwiftUI app can't receive the UIKit
//  device-token callbacks directly, so a lightweight AppDelegate captures them
//  and forwards via NotificationCenter; `AppSession` observes and PATCHes the
//  token to `/v1/auth/push-token`.
//
//  Requires the "Push Notifications" capability (and Background Modes → Remote
//  notifications for silent/content-available) — add in Signing & Capabilities.
//

import UIKit
import UserNotifications
import os

/// Shared logger for the whole push pipeline. Filter Console.app / `log stream`
/// on subsystem `com.klsingh.KidsChores` category `push` to trace registration.
let pushLog = Logger(subsystem: "com.klsingh.KidsChores", category: "push")

extension Notification.Name {
    /// Posted with `userInfo["token"] = <hex string>` when APNs registration succeeds.
    static let pushTokenReceived = Notification.Name("KidsChoresPushTokenReceived")
    /// Posted when the user taps a delivered notification (for future deep-linking).
    static let pushTapped = Notification.Name("KidsChoresPushTapped")
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // MARK: - Token

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        pushLog.notice("APNs token received (\(hex.count, privacy: .public) hex chars): \(hex, privacy: .private(mask: .hash))")
        NotificationCenter.default.post(name: .pushTokenReceived, object: nil,
                                        userInfo: ["token": hex])
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Non-fatal: no push entitlement, no network, or Simulator. Log and move on.
        pushLog.error("APNs registration FAILED: \(error.localizedDescription, privacy: .public)")
    }

    // MARK: - Presentation

    /// Show notifications while the app is foregrounded (banner + sound).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async
    -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// User tapped a notification — post for future deep-linking (routing TBD).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        NotificationCenter.default.post(name: .pushTapped, object: nil,
                                        userInfo: response.notification.request.content.userInfo)
    }
}
