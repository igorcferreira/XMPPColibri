//
//  XMPPColibriIntegrationTests.swift
//  XMPPColibriTests
//
//  Created by Igor Ferreira on 11/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import XCTest
@testable import XMPPColibri

// We use Google's public stun servers. For production apps you should deploy your own stun/turn servers.
fileprivate let defaultIceServers = ["stun:stun.l.google.com:19302",
                                     "stun:stun1.l.google.com:19302",
                                     "stun:stun2.l.google.com:19302",
                                     "stun:stun3.l.google.com:19302",
                                     "stun:stun4.l.google.com:19302"]

class XMPPColibriIntegrationTests: XCTestCase {
    let hostName = "localhost"
    var sdpExpectation: XCTestExpectation?
    
    func testCreateRoomIntegration() {
        let roomName = "Test Name"
        
        let server = CallManager(application: "Jitsi call test", domain: "meet.jitsi", server: hostName, port: 5222, iceServers: defaultIceServers, maxResolution: VideoResolution())
        server.add(self)
        
        let connectedExpectation = self.expectation(description: "Connected to XMPP")
        let roomCreationExpectation = self.expectation(description: "Room created")
        let offerExpectation = self.expectation(description: "Received offer")

        self.sdpExpectation = offerExpectation
        
        server.connect { [weak server] (connectionCompletion) in
            XCTAssertTrue(connectionCompletion, "Server failed to connect")
            connectedExpectation.fulfill()
            
            server?.create(room: roomName, user: .group(name: "Test", id: UUID().uuidString), videoEnabled: false) { (connectionCompletion) in
                XCTAssertTrue(connectionCompletion, "Server failed to connect")
                roomCreationExpectation.fulfill()
            }
        }
        self.wait(for: [connectedExpectation, offerExpectation, roomCreationExpectation], timeout: 10000)
        server.disconnect()
    }
    
    func testJoinRoomIntegration() {
        let roomName = "Test Name"
        
        let server = CallManager(application: "Jitsi call test", domain: "meet.jitsi", server: hostName, port: 5222, iceServers: defaultIceServers, maxResolution: VideoResolution())
        server.add(self)
        
        let connectedExpectation = self.expectation(description: "Connected to XMPP")
        let roomCreationExpectation = self.expectation(description: "Room created")
        let offerExpectation = self.expectation(description: "Received offer")

        self.sdpExpectation = offerExpectation
        
        server.connect { [weak server] (connectionCompletion) in
            XCTAssertTrue(connectionCompletion, "Server failed to connect")
            connectedExpectation.fulfill()
            
            server?.join(room: roomName, user: .group(name: "Test", id: UUID().uuidString), videoEnabled: false) { (connectionCompletion) in
                XCTAssertTrue(connectionCompletion, "Server failed to connect")
                roomCreationExpectation.fulfill()
            }
        }
        self.wait(for: [connectedExpectation, offerExpectation, roomCreationExpectation], timeout: 10000)
        server.disconnect()
    }
}

extension XMPPColibriIntegrationTests: CallManagerDelegate {
    func answerCall(with: CallUser, roomID: String, videoEnabled: Bool) {}
    
    func dropCall(with: CallUser, roomID: String) {}
    
    func stateChanged(on: CallManager, to: CallManagerState) {
        if to == .conference {
            self.sdpExpectation?.fulfill()
            self.sdpExpectation = nil
        }
    }
    
    func serverHasUser(update: UserUpdate) {}
}
