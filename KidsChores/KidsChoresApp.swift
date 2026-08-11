//
//  KidsChoresApp.swift
//  KidsChores
//
//  Created by Kuldeep Singh on 2026-08-01.
//

import SwiftUI

@main
struct KidsChoresApp: App {
    // Bridges UIKit push callbacks into the SwiftUI world (see PushNotifications).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Composition root built once at launch; injected as the app session.
    @State private var session = AppSession(container: AppContainer(baseURL: AppContainer.localDev))

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
    }
}
