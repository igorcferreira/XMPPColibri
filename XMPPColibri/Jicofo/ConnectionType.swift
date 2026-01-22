//
//  CommunicationType.swift
//  JitsiCall
//
//  Created by Igor Ferreira on 26/03/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation

public enum ConnectionType {
    case p2p(caller: Bool)
    case group
}
