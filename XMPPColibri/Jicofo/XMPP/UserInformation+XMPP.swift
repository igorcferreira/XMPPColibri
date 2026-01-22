//
//  UserInformation+XMPP.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 18/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation
import XMPPFramework

extension UserInformation {
    init?(element: XMPPPresence) {
        guard let audioMutedElement = element.element(forName: "audiomuted", xmlnsPrefix: "http://jitsi.org/jitmeet/audio") else {
            return nil
        }
        guard let videoMutedElement = element.element(forName: "videomuted", xmlnsPrefix: "http://jitsi.org/jitmeet/video") else {
            return nil
        }
        
        guard let from = element.from else {
            return nil
        }
        
        self.username = from.full
        self.nickname = element.nick ?? ""
        self.audioMuted = (audioMutedElement.stringValue ?? "false") == "true"
        self.videoMuted = (videoMutedElement.stringValue ?? "false") == "true"
    }
}
