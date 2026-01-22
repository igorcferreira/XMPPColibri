//
//  AppDelegate.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 09/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import UIKit
import PushKit

private let TEST_ROOM_NAME: String = "testname"

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private let callManager: CallManager = {
        let config = Config()
        let server = CallManager(application: "Jitsi call test", domain: config.domain, username: nil, server: config.hostname, port: config.port, iceServers: config.webRTCIceServers, maxResolution: VideoResolution(), focusDomain: config.focusDomain, conferencePrefix: config.conferencePrefix)
        return server
    }()
    private lazy var notificationService: NotificationService = {
        let service = NotificationService(userAlias: UIDevice.current.name, pushRegistry: self.registry)
        service.delegate = self
        return service
    }()
    
    private let registry: PKPushRegistry = {
        let registry = PKPushRegistry(queue: nil)
        registry.desiredPushTypes = [.voIP]
        return registry
    }()
 
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = self.buildMainViewController()
        window.makeKeyAndVisible()
        self.window = window
        
        let notificationConfig = NotificationConfig()
        self.notificationService.start(url: notificationConfig.url, access: notificationConfig.access, secret: notificationConfig.secret)
        
        if let content = launchOptions?[UIApplication.LaunchOptionsKey.userActivityDictionary] as? NSDictionary, let activity = content["UIApplicationLaunchOptionsUserActivityKey"] as? NSUserActivity {
            self.handle(userActivity: activity)
        }
        
        return true
    }

    
    func buildMainViewController(config: Config = Config()) -> UIViewController {
        let mainViewController = MainViewController(server: self.callManager, room: TEST_ROOM_NAME)
        return mainViewController
    }
    
    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        return self.handle(userActivity: userActivity)
    }
    
    @discardableResult
    private func handle(userActivity: NSUserActivity) -> Bool {
        return self.callManager.handle(userActivity: userActivity, videoEnabled: true, room: TEST_ROOM_NAME)
    }
}

extension AppDelegate: NotificationServiceDelegate {
    func received(notification: [String : Any], completion: @escaping () -> Void) {
        let user = CallUser.user(name: "Igor Ferreira", email: "igor@futureworkshops.com", id: UUID().uuidString)
        self.callManager.notify(room: TEST_ROOM_NAME, user: user, videoEnabled: true, completion: completion)
    }
}
