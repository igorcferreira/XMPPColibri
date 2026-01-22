//
//  Config.swift
//  WebRTC-Demo
//
//  Created by Stasel on 30/01/2019.
//  Copyright © 2019 Stasel. All rights reserved.
//

import Foundation

import Keys

// We use Google's public stun servers. For production apps you should deploy your own stun/turn servers.
fileprivate let defaultIceServers = ["stun:stun.l.google.com:19302",
                                     "stun:stun1.l.google.com:19302",
                                     "stun:stun2.l.google.com:19302"]

struct Config {
    let hostname: String
    let port: UInt16
    let domain: String
    let focusDomain: String
    let conferencePrefix: String
    let webRTCIceServers: [String]
    let callServerURL: URL
    
    init(hostname: String = XMPPColibriKeys().serverHostname,
         port: UInt16 = UInt16(XMPPColibriKeys().xMPPPort)!,
         domain: String = XMPPColibriKeys().xMPPDomain,
         focusDomain: String = XMPPColibriKeys().xMPPFocusDomain,
         conferencePrefix: String = XMPPColibriKeys().xMPPConferencePrefix,
         webRTCIceServers: [String] = defaultIceServers) {
        self.hostname = hostname
        self.domain = domain
        self.port = port
        self.focusDomain = focusDomain
        self.conferencePrefix = conferencePrefix
        self.webRTCIceServers = webRTCIceServers
        self.callServerURL = URL(string: "https://\(hostname)")!
    }
}
