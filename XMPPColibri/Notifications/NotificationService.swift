//
//  NotificationService.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 23/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation
import FWTNotifiable
import PushKit

protocol NotificationServiceDelegate: class {
    func received(notification: [String: Any], completion: @escaping ()->Void)
}

class NotificationService: NSObject {
    weak var delegate: NotificationServiceDelegate?
    
    private let notificationCenter: UNUserNotificationCenter
    private let operationQueue: DispatchQueue
    private var notifiableManager: NotifiableManager!
    private let userAlias: String
    private let registry: PKPushRegistry
    
    init(userAlias: String, pushRegistry: PKPushRegistry, notificationCenter: UNUserNotificationCenter = .current(), delegate: NotificationServiceDelegate? = nil, queue: DispatchQueue = DispatchQueue(label: "", qos: .userInteractive)) {
        self.notificationCenter = notificationCenter
        self.operationQueue = queue
        self.delegate = delegate
        self.userAlias = userAlias
        self.registry = pushRegistry
        super.init()
        self.notifiableManager = NotifiableManager(didRegister: { [weak self] (manager, data) in
            self?.updateToken(data: data)
        }, didRecieve: nil)
        self.registry.delegate = self
        self.registry.desiredPushTypes = [.voIP]
    }
    
    func start(url: URL, access: String, secret: String, group: String? = nil) {
        NotifiableManager.configure(url: url, accessId: access, secretKey: secret, groupId: group)
        self.registerForNotifications()
    }
    
    func registerForNotifications() {
        if let data = self.registry.pushToken(for: .voIP) {
            NotifiableManager.application(UIApplication.shared, didRegisterForRemoteNotificationsWithDeviceToken: data)
        } else {
            print("Failure")
        }
    }
    
    private func updateToken(data: Data) {
        self.notifiableManager.register(name: UIDevice.current.name,
                                        userAlias: self.userAlias,
                                        locale: Locale.autoupdatingCurrent,
                                        properties: nil,
                                        completion: nil)
    }
}

extension NotificationService: PKPushRegistryDelegate {
    func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        guard type == .voIP else { return }
        NotifiableManager.application(UIApplication.shared, didRegisterForRemoteNotificationsWithDeviceToken: pushCredentials.token)
    }
    
    func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload, for type: PKPushType, completion: @escaping () -> Void) {
        guard type == .voIP else { return }
        guard let dictionary = payload.dictionaryPayload as? [String: Any] else { return }
        if let delegate = self.delegate {
            delegate.received(notification: dictionary, completion: completion)
        } else {
            completion()
        }
    }
}
