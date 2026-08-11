//
//  DeepLink.swift
//  KidsChores
//
//  Where a tapped push notification should land. The APNs payload is parsed into
//  one of these intents; each root view then interprets the intent for its own
//  IA (a parent's "review this" is the Inbox; a teen's is the task in Today).
//
//  Expected APNs `userInfo` contract (any of these forms works):
//    • { "deep_link": "inbox" }                       → .inbox
//    • { "deep_link": "task/<instance_id>" }           → .task(id:)
//    • { "type": "approval_request" | "claim_*" }      → .inbox
//    • { "type": "task_reminder"|"task_due"|"task_*",
//        "task_instance_id": "<id>" }                  → .task(id:)
//  Accepted id keys: task_instance_id, instance_id, task_id.
//

import Foundation

enum DeepLink: Equatable {
    /// The parent's approvals/claims queue.
    case inbox
    /// A specific task instance (teen → Today + TaskDetail).
    case task(id: String)

    /// Best-effort parse of an APNs `userInfo` payload. `nil` if it carries no
    /// recognizable destination (a plain informational push).
    init?(userInfo: [AnyHashable: Any]) {
        // 1. Explicit route string wins.
        if let route = (userInfo["deep_link"] as? String) ?? (userInfo["route"] as? String) {
            if route == "inbox" { self = .inbox; return }
            if route.hasPrefix("task/") {
                let id = String(route.dropFirst("task/".count))
                if !id.isEmpty { self = .task(id: id); return }
            }
        }

        let taskID = (userInfo["task_instance_id"] as? String)
            ?? (userInfo["instance_id"] as? String)
            ?? (userInfo["task_id"] as? String)

        // 2. Infer from the notification type.
        let type = ((userInfo["type"] as? String) ?? (userInfo["category"] as? String))?.lowercased()
        switch type {
        case let t? where t.contains("approval") || t.contains("claim") || t.contains("submit"):
            self = .inbox
        case let t? where t.contains("task") || t.contains("reminder") || t.contains("due"):
            self = taskID.map(DeepLink.task(id:)) ?? .inbox
        default:
            // 3. No type, but an id → treat as a task; otherwise nothing to open.
            guard let taskID else { return nil }
            self = .task(id: taskID)
        }
    }
}
