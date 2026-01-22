//
//  SignalingCommunicationDelegate.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 18/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation

protocol SignalingCommunicationDelegate: class {
    func received(answer: String, focus: Bool, session: String)
    func received(offer: String, focus: Bool, session: String, completion: @escaping (_ answer: String)->Void)
    func userDidJoin(userId: String, information: UserInformation?)
    func userDidLeft(userId: String, information: UserInformation?)
    func userUpdatedInformation(userId: String, information: UserInformation?)
    func received(candidate: String, mid: String, index: Int32, session: String)
    func changedOwnership(isOwner: Bool)
    func requestOffer(session: String, completion: @escaping (_ offer: Result<String, Error>)->Void)
    func disconnected()
    func leftRoom()
    func finishedRenegotiation()
    func joinedRoom()
}
