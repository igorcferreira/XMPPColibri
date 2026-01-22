//
//  SignalingServerState.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 19/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation

public enum CallManagerState: UInt {
    case disconnected
    case connecting
    case connected
    case joiningConference
    case conference
}

public enum UserUpdate {
    case joined(userId: String, information: UserInformation?)
    case updated(userId: String, information: UserInformation?)
    case left(userId: String, information: UserInformation?)
}
