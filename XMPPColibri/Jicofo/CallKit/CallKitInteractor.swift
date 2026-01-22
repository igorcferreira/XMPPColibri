//
//  CallKitInteractor.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 20/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation
import CallKit
import AVFoundation

enum CallKitContact {
    
    var id: String {
        switch self {
        case .generic(_, let id):
            return id
        case .user(_, _, let id):
            return id
        }
    }
    
    case generic(name: String, id: String)
    case user(email: String, name: String, id: String)
}

fileprivate extension CallKitContact {
    var handle: CXHandle {
        switch self {
        case .generic(let name, _):
            return CXHandle(type: .generic, value: name)
        case .user(let email, _, _):
            return CXHandle(type: .emailAddress, value: email)
        }
    }
    
    var localizedName: String {
        switch self {
        case .generic(let name, _):
            return name
        case .user(_, let name, _):
            return name
        }
    }
}

protocol CallKitInteractorDelegate: class {
    func activate(session: AVAudioSession)
    func deactivate(session: AVAudioSession)
    func answered(call: String, completion: @escaping (Bool)->Void)
    func dropped(call: String, completion: @escaping ()->Void)
    func switchedMute(call: String, muted: Bool)
}

class CallKitInteractor: NSObject {
    
    let applicationName: String
    let videoEnabled: Bool
    weak var delegate: CallKitInteractorDelegate?
    let logger: Logger
    
    private var calls = [String: UUID]()
    private lazy var provider = CXProvider(configuration: self.providerConfiguration)
    private lazy var providerConfiguration: CXProviderConfiguration = {
        let configuration = CXProviderConfiguration(localizedName: self.applicationName)
        configuration.supportsVideo = self.videoEnabled
        configuration.maximumCallsPerCallGroup = 1
        configuration.maximumCallGroups = 1
        configuration.supportedHandleTypes = [.generic, .emailAddress]
        return configuration
    }()
    private lazy var callController = CXCallController()
    private lazy var dispatchQueue = DispatchQueue(label: "CallKitInteractor.Queue")
    
    
    init(applicationName: String, videoEnabled: Bool = false, logger: Logger) {
        self.applicationName = applicationName
        self.videoEnabled = videoEnabled
        self.logger = logger
        super.init()
        self.provider.setDelegate(self, queue: .main)
    }
    
    func notifyIncomingCall(from contact: CallKitContact, id: UUID? = nil, completion: @escaping () -> Void) -> String {
        let validId = id ?? UUID()
        let update = CXCallUpdate()
        update.remoteHandle = contact.handle
        update.hasVideo = self.videoEnabled
        update.supportsHolding = false
        update.supportsGrouping = false
        update.localizedCallerName = contact.localizedName
        update.supportsDTMF = false
        self.provider.reportNewIncomingCall(with: validId, update: update) { _ in }
        self.calls[contact.id] = validId
        
        return validId.uuidString
    }
    
    func dropCall(id: String) -> String? {
        guard let uuid = self.calls[id] else {
            return nil
        }
        self.stopCall(id: uuid)
        return uuid.uuidString
    }
    
    func startcall(to contact: CallKitContact, id: UUID?) -> String {
        let validId = id ?? UUID()
        let action = CXStartCallAction(call: validId, handle: contact.handle)
        let transaction = CXTransaction(action: action)
        self.calls[contact.id] = validId
        DispatchQueue.main.async { [weak self] in
            self?.callController.request(transaction, completion: { _ in })
        }
        return validId.uuidString
    }
    
    func stopCalls() {
        
        guard !self.calls.isEmpty else { return }
        
        let callsID = self.calls.compactMap({ $0.value })
        let actions = callsID.map({ CXEndCallAction(call: $0) })
        let transaction = CXTransaction(actions: actions)
        self.calls.removeAll()
        DispatchQueue.main.async { [weak self] in
            self?.callController.request(transaction, completion: { (error) in
                if let error = error {
                    self?.logger.log("Call kit error: \(error)")
                }
            })
        }
    }
    
    func stopCall(id: UUID) {
        let action = CXEndCallAction(call: id)
        let transaction = CXTransaction(action: action)
        
        if let index = self.calls.firstIndex(where: { $0.value == id }) {
            self.calls.remove(at: index)
        }
        
        DispatchQueue.main.async { [weak self] in
            self?.callController.request(transaction, completion: { _ in })
        }
    }
}

extension CallKitInteractor: CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        let all = self.calls
        all.forEach({ self.stopCall(id: $0.value) })
    }
    
    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        action.fulfill(withDateStarted: Date())
    }
    
    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        if let delegate = self.delegate {
            delegate.dropped(call: action.callUUID.uuidString) {
                action.fulfill(withDateEnded: Date())
            }
        } else {
            action.fail()
        }
    }
    
    func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        self.delegate?.switchedMute(call: action.callUUID.uuidString, muted: action.isMuted)
        action.fulfill()
    }
    
    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        if let delegate = self.delegate {
            delegate.answered(call: action.callUUID.uuidString) { (success) in
                if success {
                    action.fulfill(withDateConnected: Date())
                } else {
                    action.fail()
                }
            }
        } else {
            action.fail()
        }
    }
    
    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        self.delegate?.activate(session: audioSession)
    }
    
    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        self.delegate?.deactivate(session: audioSession)
    }
}
