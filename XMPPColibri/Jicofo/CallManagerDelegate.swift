//
//  CallManagerDelegate.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 19/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation

/// Protocol used by the `CallManager` to report state changes
public protocol CallManagerDelegate: class {
    func stateChanged(on: CallManager, to: CallManagerState)
    func serverHasUser(update: UserUpdate)
    func answerCall(with: CallUser, roomID: String, videoEnabled: Bool)
    func dropCall(with: CallUser, roomID: String)
}

class CallManagerObserver: Hashable, CallManagerDelegate {
    static func == (lhs: CallManagerObserver, rhs: CallManagerObserver) -> Bool {
        return lhs.observableId == rhs.observableId
    }
    
    let observableId = UUID()
    private(set) weak var delegate: CallManagerDelegate?
    
    init(delegate: CallManagerDelegate) {
        self.delegate = delegate
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(self.observableId)
    }
    
    func stateChanged(on: CallManager, to: CallManagerState) {
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.stateChanged(on: on, to: to)
        }
    }
    
    func serverHasUser(update: UserUpdate) {
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.serverHasUser(update: update)
        }
    }
    
    func answerCall(with: CallUser, roomID: String, videoEnabled: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.answerCall(with: with, roomID: roomID, videoEnabled: videoEnabled)
        }
    }
    
    func dropCall(with: CallUser, roomID: String) {
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.dropCall(with: with, roomID: roomID)
        }
    }
}
