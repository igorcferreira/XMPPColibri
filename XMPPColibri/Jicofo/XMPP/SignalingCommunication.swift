//
//  SignallingCommunication.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 10/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation
import XMPPFramework

fileprivate struct CandidateItem {
    let channel: String
    let sdp: String
}

private struct SessionInformation {
    //For the cases where session updates are necessary, the SID is stored
    let sid: String
    
    //Raw SDP generated from the offer
    let sdp: String
    
    //JID of the actor that started the session, used for Jingle communications
    let initiator: XMPPJID
    
    //JID of the peer of the session
    let peer: XMPPJID
    
    //A flag to indicate if the session was started by the focus (server) or by other peer
    let focus: Bool
    
    //The XML string from the original Jingle element (not parsed to SDP).
    //This is used to help to compose new offers on source-add
    let jingle: String
    
    //The JVB session (part of the Jingle), to compose a better XML response
    let bridgeSession: String?
    
    func mutating(sdp: String, jingle: String) -> SessionInformation {
        return SessionInformation(sid: self.sid,
                                  sdp: sdp,
                                  initiator: self.initiator,
                                  peer: self.peer,
                                  focus: self.focus,
                                  jingle: jingle,
                                  bridgeSession: self.bridgeSession)
    }
    
    init(sid: String, sdp: String, initiator: XMPPJID, peer: XMPPJID, focus: Bool, jingle: String, bridgeSession: String?) {
        self.sid = sid
        self.sdp = sdp
        self.initiator = initiator
        self.peer = peer
        self.focus = focus
        self.jingle = jingle
        self.bridgeSession = bridgeSession
    }
    
    init?(sid: String, data: [AnyHashable: Any], focusUser: String) {
        guard let sdp = data["sdp"] as? String else {
            return nil
        }
        
        guard let initiator = data["initiator"] as? String, let initiatorJID = XMPPJID(string: initiator) else {
            return nil
        }
        
        guard let peer = data["from"] as? String, let peerJID = XMPPJID(string: peer) else {
            return nil
        }
        
        guard let jingle = data["jingle"] as? String else { return nil }

        self.sid = sid
        self.sdp = sdp
        self.initiator = initiatorJID
        self.jingle = jingle
        self.peer = peerJID
        self.focus = (initiatorJID.resource?.hasPrefix(focusUser) ?? false)
        self.bridgeSession = data["bridge-session"] as? String
    }
}

/// Object resposible to talk with the XMPP server
public class SignalingCommunication: NSObject {
    private let operationTimeout: TimeInterval = 10000.0
    
    weak var delegate: SignalingCommunicationDelegate?
    
    private let server: String
    private let port: UInt16
    private let name: String?
    internal let focusUser: String
    
    private var room: XMPPRoom?
    private var sessions: [String: SessionInformation] = [:]
    private var bridgeSession: String?
    private var answer: String?
    private var type: ConnectionType = .group
    
    private(set) var roomOwner: Bool = false {
        didSet {
            self.delegate?.changedOwnership(isOwner: self.roomOwner)
        }
    }
    
    private(set) var nickname: String?
    
    var roomName: String? {
        return self.room?.roomJID.full
    }
    
    var audioMuted = false {
        didSet {
            self.updatePresence()
        }
    }
    var videoMuted = false {
       didSet {
           self.updatePresence()
       }
    }
    
    var connected: Bool {
        return self.stream.isConnected
    }
    
    private var connectCompletion: ((Bool)->Void)?
    private var roomJoinedCompletion: ((Bool)->Void)?
    
    private var roomsRequest = [String: String]()
    private lazy var sdpUtil = XMPPJingleSDPUtil()
    
    private lazy var operationQueue = DispatchQueue(label: "Support.SignallingCommunication", qos: .background)
    private lazy var stream: XMPPStream = {
        let stream = XMPPStream()
        stream.hostName = self.server
        stream.hostPort = self.port
        stream.addDelegate(self, delegateQueue: self.operationQueue)
        return stream
    }()
    private lazy var jingle: XMPPJingle = {
        let jingle = XMPPJingle()
        jingle.addDelegate(self, delegateQueue: self.operationQueue)
        return jingle
    }()
    let roster: XMPPRoster
    let logger: Logger
    let capabilities: XMPPCapabilities
    
    /// Initializer of the object that will be resposible to talk with the XMPP server
    /// - Parameters:
    ///   - username: This will be name displayed to the other users in the room.
    ///   - focusUser: This is the expected name of the Jicofo user in the XMPP domain. By default, the value is "focus"
    ///   - server: IP/domain of the XMPP server
    ///   - port: Port used for the XMPP communication
    init(username: String? = nil, focusUser: String = "focus", server: String, port: UInt16, logger: Logger) {
        self.server = server
        self.port = port
        self.name = username
        self.focusUser = focusUser
        self.logger = logger
        self.capabilities = XMPPCapabilities(capabilitiesStorage: XMPPCapabilitiesCoreDataStorage(inMemoryStore: ()))
        self.roster = XMPPRoster(rosterStorage: XMPPRosterMemoryStorage())
        super.init()
        
        self.roster.addDelegate(self, delegateQueue: self.operationQueue)
        self.roster.autoFetchRoster = false
        self.roster.autoAcceptKnownPresenceSubscriptionRequests = false
        
        self.capabilities.autoFetchHashedCapabilities = true
        self.capabilities.autoFetchNonHashedCapabilities = true
        self.capabilities.autoFetchMyServerCapabilities = true
        self.capabilities.addDelegate(self, delegateQueue: self.operationQueue)
        
        self.capabilities.activate(self.stream)
        self.jingle.activate(self.stream)
        self.roster.activate(self.stream)
    }
    
    func connect(username: String, completion: @escaping (Bool) -> Void) {
        guard self.stream.isDisconnected else {
            completion(true)
            return
        }
        self.stream.myJID = XMPPJID(string: username)
        
        do {
            self.connectCompletion = completion
            try self.stream.connect(withTimeout: self.operationTimeout)
        } catch {
            self.completeAuthentication(success: false)
        }
    }
    
    func create(roomName: String, nickname: String, focusDomain: String, type: ConnectionType, completion: @escaping (Bool) -> Void) {
        
        if let room = self.room {
            room.leave()
            self.clear(room: room)
        }
        
        self.type = type
        self.roomJoinedCompletion = completion
        if let iqId = self.sendConferenceRequest(roomName: roomName, domain: focusDomain) {
            #warning("The multipe ID storage, and single completion may cause invalid behaviour")
            self.roomsRequest[iqId] = roomName
        }
    }
    
    func join(roomName: String, domain: String, type: ConnectionType, completion: @escaping (Bool) -> Void) {
        guard self.stream.isConnected else {
            completion(false)
            return
        }
        guard let roomJID = XMPPJID(user: roomName, domain: domain, resource: nil) else {
            completion(false)
            return
        }
        self.type = type
        self.roomJoinedCompletion = completion
        self.join(roomJID: roomJID, sender: self.stream)
    }
    
    func leaveRoom(session: String?) {
        guard let room = self.room else {
            return
        }
        if let session = session {
            self.terminateSession(room: room, sid: session)
        }
        room.leave()
        self.clear(room: room)
    }
    
    func disconnect(session: String?) {
        guard !self.stream.isDisconnected else { return }
        self.leaveRoom(session: session)
        self.stream.disconnectAfterSending()
    }
    
    func completeAuthentication(success: Bool) {
        self.connectCompletion?(success)
        self.connectCompletion = nil
    }
    
    func initiateNewSession(peer: String) {
        // We will never initiate a new session if we are not a caller
        // on a P2P communication.
        guard case .p2p(let caller) = self.type, caller else {
            self.logger.log("Non-caller tried to start a P2P call with \(peer)")
            return
        }
        guard let peerJID = XMPPJID(string: peer) else { return }
        guard let myJID = self.stream.myJID else { return }
        guard let room = self.room?.roomJID else { return }
        guard self.stream.isConnected else { return }
        guard let initiator = XMPPJID(user: room.user, domain: room.domain, resource: nickname) else {
            return
        }
        
        let sessionID = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        self.delegate?.requestOffer(session: sessionID, completion: { [weak self] (result) in
            guard case .success(let sdp) = result else { return }
            guard let strongSelf = self else { return }
            
            strongSelf.logger.log("Offer SDP: \(sdp)")
            
            guard let iq = strongSelf.sdpUtil.sdp(toXMPP: sdp, action: "session-initiate", initiator: initiator, target: peerJID, uid: UUID().uuidString, sid: sessionID) else { return }
            iq.addAttribute(withName: "from", stringValue: initiator.full)
            guard let jingle = iq.elements(forName: "jingle").first else { return }
            let session = SessionInformation(sid: sessionID, sdp: sdp, initiator: myJID, peer: peerJID, focus: false, jingle: jingle.xmlString, bridgeSession: nil)
            strongSelf.sessions[sessionID] = session
            strongSelf.stream.send(iq)
        })
    }
    
    func update(candidate: String, media: String?, sid: String) {
        guard self.stream.isConnected else {
            return
        }
        
        guard let session = self.sessions[sid] else {
            return
        }
        
        guard let element = self.sdpUtil.candidate(toXMPP: ["candidate":candidate], media: media, action: "transport-info", initiator: self.stream.myJID, target: session.peer, uid: UUID().uuidString, sid: sid) else {
            return
        }
        self.stream.send(element)
    }
    
    private func clear(room sender: XMPPRoom) {
        sender.removeDelegate(self)
        sender.deactivate()
        self.sessions.removeAll()
        self.room = nil
        self.bridgeSession = nil
        self.delegate?.leftRoom()
    }
}

// MARK: - XMPPCapabilitiesDelegate
extension SignalingCommunication: XMPPCapabilitiesDelegate {
    public func myFeatures(for sender: XMPPCapabilities) -> [String] {
        //Caps module
        return ["http://jabber.org/protocol/disco#info",
                "http://jabber.org/protocol/caps",
                //XMPPRoom module
                "http://jabber.org/protocol/muc",
                //Roster Module
                "jabber:x:data",
                "jabber:iq:roster",
                //Jingle protocol
                "urn:xmpp:jingle:1",
                "urn:xmpp:jingle:apps:dtls:0",
                "urn:xmpp:jingle:apps:rtp:rtcp-fb:0",
                "urn:xmpp:jingle:apps:rtp:rtp-hdrext:0",
                "urn:xmpp:jingle:apps:grouping:0",
                "urn:xmpp:jingle:apps:rtp:0",
                "urn:xmpp:jingle:apps:rtp:1",
                //Data support
                "urn:xmpp:jingle:transports:dtls-sctp:1",
                //Audio support
                "urn:xmpp:jingle:apps:rtp:audio",
                //Video support
                "urn:xmpp:jingle:apps:rtp:video",
                //ICE-Candidate support
                "urn:xmpp:jingle:transports:raw-udp:1",
                "urn:xmpp:jingle:transports:ice-udp:1",
                //Mux handling
                "urn:ietf:rfc:4588",
                "urn:ietf:rfc:5761",
                "urn:ietf:rfc:5888"]
    }
}

// MARK: - XMPPJingleDelegate
extension SignalingCommunication: XMPPJingleDelegate {
    public func didReceiveSessionMsg(_ sid: String, type: String, data: [AnyHashable : Any]) {
        self.logger.log("Session [\(sid)] message received. Type: \(type)")
        
        switch type {
        case "source-add":
            self.addSource(sid: sid, data: data)
        case "source-remove":
            self.removeSource(data: data)
        case "session-initiate":
            self.initiateSession(sid, data: data)
        case "session-accept":
            self.sessionAccepted(sid, data: data)
        default: break
        }
    }
    
    private func addSource(sid: String, data: [AnyHashable: Any]) {
        
        guard let session = self.sessions[sid] else { return }
        guard let jingle = data["jingle"] as? String else { return }
        guard let jingleElement = try? XMPPElement(xmlString: jingle) else { return }
        guard let originalJingle = try? XMPPElement(xmlString: session.jingle) else { return }
        
        jingleElement.elements(forName: "content").forEach({
            guard let contentName = $0.attributeStringValue(forName: "name"),
                let contentDescription = $0.findDescription(),
                let children = contentDescription.children,
                let originalContent = originalJingle.findContent(named: contentName),
                let originalDescription = originalContent.findDescription() else {
                    return
            }
            
            //Currently, the code is alwyas adding the childs (source/source-group)
            //to the original Jingle, without looking for duplications
            children
                .compactMap({ $0.copy() as? DDXMLNode })
                .forEach({ originalDescription.addChild($0) })
        })
        
        //Parse the new composed jingle
        guard let sdp = self.sdpUtil.xmppElement(toSDP: originalJingle) else { return }
        
        #warning("Currently, the code always expects the SDP offer/answer to be complete, without checking for concurrency")
        
        //Re-negotiate, based in the new SDP string
        self.delegate?.received(offer: sdp, focus: session.focus, session: session.sid, completion: { [weak self] (answer) in
            guard let strongSelf = self else { return }
            strongSelf.sessions[sid] = session.mutating(sdp: sdp, jingle: originalJingle.xmlString)
            strongSelf.delegate?.finishedRenegotiation()
        })
    }
    
    private func removeSource(data: [AnyHashable: Any]) {
        #warning("Currently, the code is not removing source. In a green path for 1-2-1, this is not needed, but it may become important for groups")
    }
    
    private func declineSession(_ sid: String) {
        if let room = self.room {
            self.terminateSession(room: room, sid: sid, reason: "Connection declined")
        }
    }
    
    private func initiateSession(_ sid: String, data: [AnyHashable: Any]) {
        
        // If this is a P2P communication, and the user is the caller,
        // we should ignore any attempt to start a new session
        if case .p2p(let caller) = self.type, caller {
            // We terminate the attempt to start a session,
            // so the system do not retry any connection
            self.declineSession(sid)
            return
        }
        
        guard let session = SessionInformation(sid: sid, data: data, focusUser: self.focusUser) else {
            return
        }
        
        // If we are on a P2P connection, and the focus try to open a session,
        // we ignore it.
        if case .p2p = self.type, session.focus {
            // We terminate the attempt to start a session,
            // so the system do not retry any connection
            self.declineSession(sid)
            return
        }
        
        self.bridgeSession = session.bridgeSession
        
        self.delegate?.received(offer: session.sdp, focus: session.focus, session: sid, completion: { [weak self] (answer) in
            guard let strongSelf = self else { return }
            strongSelf.sessions[sid] = session
            strongSelf.comunicate(answer: answer, initiator: session.initiator, sender: session.peer, sid: sid)
        })
        self.handleContentCandidate(sdp: session.sdp, session: sid)
    }
    
    private func sessionAccepted(_ sid: String, data: [AnyHashable: Any]) {
        
        guard case .p2p = self.type else {
            // If this is not a P2P call, there is no moment where the client should receive a session-accept.
            self.logger.logAndFail("session-accept received during a goup call. Which is invalid")
            return
        }
        
        guard let session = SessionInformation(sid: sid, data: data, focusUser: self.focusUser) else {
            return
        }
        self.delegate?.received(answer: session.sdp, focus: session.focus, session: sid)
        self.handleContentCandidate(sdp: session.sdp, session: sid)
    }
    
    func handleContentCandidate(sdp: String, session: String) {
        guard let elements = JAHConvertSDP.dictionary(forSDP: sdp, withCreatorRole: "initiator"), let contents = elements["contents"] as? [[String: Any]] else {
            return
        }
        
        contents.forEach({ content in
            guard let name = content["name"] as? String else { return }
            guard let transport = content["transport"] as? [String: Any] else { return }
            guard let candidates = transport["candidates"] as? [[String: Any]] else { return }
            candidates.enumerated().forEach { (index, candidate) in
                if let sdp = JAHConvertSDP.sdp(forCandidate: candidate) {
                    self.delegate?.received(candidate: sdp, mid: name, index: Int32(index), session: session)
                }
            }
        })
    }
    
    public func didReceiveTransportMsg(_ sid: String, type: String, data: [AnyHashable : Any]) {
        self.logger.log("Session [\(sid)] transport received. Type: \(type) with data: \(data)")
        
        if let candidate = data["candidate"] as? String, let media = data["id"] as? String {
            let index = (data["index"] as? Int) ?? 0
            self.delegate?.received(candidate: candidate, mid: media, index: Int32(index), session: sid)
        }
    }
    
    public func didReceiveContentMsg(_ sid: String, type: String, data: [AnyHashable : Any]) {
        self.logger.log("Session [\(sid)] content received. Type: \(type)")
    }
    
    public func didReceiveDescriptionMsg(_ sid: String, type: String, data: [AnyHashable : Any]) {
        self.logger.log("Session [\(sid)] description received. Type: \(type)")
    }
    
    public func didReceiveError(_ sid: String, error data: [AnyHashable : Any]) {
        self.logger.log("Session [\(sid)] error received: \(data)")
    }
}

// MARK: - XMPPRoomDelegate
extension SignalingCommunication: XMPPRoomDelegate {
    
    public func xmppRoom(_ sender: XMPPRoom, didReceive message: XMPPMessage, fromOccupant occupantJID: XMPPJID) {
        self.logger.log("[Room message] \(message)")
    }
    
    public func xmppRoom(_ sender: XMPPRoom, occupantDidJoin occupantJID: XMPPJID, with presence: XMPPPresence) {
        self.logger.log("User did join: \(presence)")
        guard let from = presence.from, let userId = from.resource else {
            return
        }
        self.delegate?.userDidJoin(userId: userId, information: UserInformation(element: presence))
    }
    
    public func xmppRoom(_ sender: XMPPRoom, occupantDidUpdate occupantJID: XMPPJID, with presence: XMPPPresence) {
        self.logger.log("User updated presence: \(presence)")
        guard let from = presence.from, let userId = from.resource else {
            return
        }
        self.delegate?.userUpdatedInformation(userId: userId, information: UserInformation(element: presence))
    }
    
    public func xmppRoom(_ sender: XMPPRoom, occupantDidLeave occupantJID: XMPPJID, with presence: XMPPPresence) {
        self.logger.log("User left the room: \(presence)")
        guard let from = presence.from, let userId = from.resource else {
            return
        }
        self.delegate?.userDidLeft(userId: userId, information: UserInformation(element: presence))
    }
    
    public func xmppRoomDidJoin(_ sender: XMPPRoom) {
        self.logger.log("Connected to room: \(sender)")
        self.room = sender
        self.roomJoinedCompletion?(true)
        self.roomJoinedCompletion = nil
        self.delegate?.joinedRoom()
    }
    
    public func xmppRoomDidLeave(_ sender: XMPPRoom) {
        self.logger.log("Disconnected from room: \(sender)")
        self.clear(room: sender)
    }
}

#if DEBUG
extension SignalingCommunication {
    //Received logs
    
    public func xmppStream(_ sender: XMPPStream, didReceiveCustomElement element: DDXMLElement) {
        self.logger.log("[Received \(self.currentDate)] - \(element)")
    }
    
    public func xmppStream(_ sender: XMPPStream, didReceive presence: XMPPPresence) {
        self.logger.log("[Received \(self.currentDate)] - \(presence)")
    }
    
    public func xmppStream(_ sender: XMPPStream, didReceive message: XMPPMessage) {
        self.logger.log("[Received \(self.currentDate)] - \(message)")
    }
    
    //Sent loggs
    
    public func xmppStream(_ sender: XMPPStream, didSendCustomElement element: DDXMLElement) {
        self.logger.log("[Sent \(self.currentDate)] - \(element)")
    }
    
    public func xmppStream(_ sender: XMPPStream, didSend presence: XMPPPresence) {
        self.logger.log("[Sent \(self.currentDate)] - \(presence)")
    }
    
    public func xmppStream(_ sender: XMPPStream, didSend iq: XMPPIQ) {
        self.logger.log("[Sent \(self.currentDate)] - \(iq)")
    }
    
    public func xmppStream(_ sender: XMPPStream, didSend message: XMPPMessage) {
        self.logger.log("[Sent \(self.currentDate)] - \(message)")
    }
}
#endif

extension SignalingCommunication {
    private var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd/yyyy HH:mm:ss"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }

    private var currentDate: String {
        return self.formatter.string(from: Date())
    }
}

// MARK: - XMPPStreamDelegate
extension SignalingCommunication: XMPPStreamDelegate {
    public func xmppStreamDidAuthenticate(_ sender: XMPPStream) {
        self.completeAuthentication(success: true)
    }
    
    public func xmppStreamConnectDidTimeout(_ sender: XMPPStream) {
        self.logger.log("Connectiond attempt did timeout")
        self.completeAuthentication(success: false)
    }
    
    public func xmppStream(_ sender: XMPPStream, didNotAuthenticate error: DDXMLElement) {
        self.logger.log("Failed to authenticate to server: \(error)")
        self.completeAuthentication(success: false)
    }
    
    public func xmppStreamDidDisconnect(_ sender: XMPPStream, withError error: Error?) {
        if let error = error {
            self.logger.log("Disconnected with error: \(error)")
        } else {
            self.logger.log("Disconnected")
        }
        self.completeAuthentication(success: false)
        if let room = self.room {
            self.clear(room: room)
        }
        self.delegate?.disconnected()
    }
    
    public func xmppStreamDidConnect(_ sender: XMPPStream) {
        do {
            try self.stream.authenticateAnonymously()
        } catch {
            self.logger.log("Failed to authenticate to server: \(error.localizedDescription)")
            self.completeAuthentication(success: false)
        }
    }
    
    public func xmppStream(_ sender: XMPPStream, didReceive iq: XMPPIQ) -> Bool {
        self.logger.log("[Received \(self.currentDate)] - \(iq)")
        
        guard let _ = iq.from else {
            return false
        }
        
        guard let elementID = iq.elementID, let _ = self.roomsRequest.removeValue(forKey: elementID) else {
            return false
        }
        
        guard let conference = iq.element(forName: "conference", xmlnsPrefix: "http://jitsi.org/protocol/focus") else {
            self.roomJoinedCompletion?(false)
            return false
        }
        
        return self.join(conference: conference, sender: sender)
    }
    
    public func xmppStream(_ sender: XMPPStream, didFailToSend iq: XMPPIQ, error: Error) {
        self.logger.log("[Fail to send \(self.currentDate)] - \(iq). Error: \(error)")
        self.roomJoinedCompletion?(false)
    }
}

extension SignalingCommunication {
    private func terminateSession(room: XMPPRoom, sid: String, reason: String? = nil) {
        
        guard self.stream.isConnected else {
            return
        }
        
        guard let session = self.sessions[sid] else {
            return
        }
        
        guard let myJID = self.stream.myJID else {
            return
        }
        
        let jid = XMPPElement(name: "jingle", xmlns: "urn:xmpp:jingle:1")
        jid.addAttribute(withName: "action", stringValue: "session-terminate")
        jid.addAttribute(withName: "sid", stringValue: sid)
        
        if let reason = reason {
            let application = XMPPElement(name: "unsupported-applications")
            let text = XMPPElement(name: "text", stringValue: reason)
            let reasonElement = XMPPElement(name: "reason")
            reasonElement.addChild(application)
            reasonElement.addChild(text)
            jid.addChild(reasonElement)
        }
        
        let iq = XMPPIQ(type: "set", child: jid)
        iq.addAttribute(withName: "from", stringValue: myJID.full)
        iq.addAttribute(withName: "to", stringValue: "\(session.peer.full)")
        iq.addAttribute(withName: "id", stringValue: UUID().uuidString)
        
        self.stream.send(iq)
        
        self.sessions.removeValue(forKey: sid)
    }
    
    private func comunicate(answer: String, initiator: XMPPJID, sender: XMPPJID, sid: String) {
        guard self.stream.isConnected else { return }

        if let jingle = self.sdpUtil.sdp(toXMPP: answer, action: "session-accept", initiator: initiator, bridgeSession: self.bridgeSession, responder: self.stream.myJID!.full, target: sender, uid: UUID().uuidString, sid: sid) {
            self.stream.send(jingle)
        }
    }
    
    private func sendConferenceRequest(roomName: String, domain: String) -> String? {
        
        guard let myJID = self.stream.myJID?.full, let domainJID = XMPPJID(string: domain) else {
            self.logger.log("Not sending conference request to \(roomName) domain: \(domain). My jid: \(self.stream.myJID?.full ?? "[nil]")")
            return nil
        }
        
        let iqId = UUID().uuidString
        let iq = XMPPIQ(type: "set", to: domainJID, elementID: iqId)
        iq.addAttribute(withName: "from", stringValue: myJID)
        
        let conference = XMPPElement(name: "conference", xmlns: "http://jitsi.org/protocol/focus")
        conference.addAttribute(withName: "room", stringValue: roomName)
        
        iq.addChild(conference)
        
        self.stream.send(iq)
        
        return iqId
    }
    
    public func xmppStream(_ sender: XMPPStream, willSend presence: XMPPPresence) -> XMPPPresence? {
        if let username = self.name {
            presence.addNick(username)
        }
        
        let audioMuted = XMPPElement(name: "audiomuted", xmlns: "http://jitsi.org/jitmeet/audio")
        audioMuted.stringValue = self.audioMuted ? "true" : "false"
        presence.addChild(audioMuted)
        
        let videoType = XMPPElement(name: "videoType", xmlns: "http://jitsi.org/jitmeet/video")
        videoType.stringValue = "camera"
        presence.addChild(videoType)
        
        let videoMuted = XMPPElement(name: "videomuted", xmlns: "http://jitsi.org/jitmeet/video")
        videoMuted.stringValue = self.videoMuted ? "true" : "false"
        presence.addChild(videoMuted)
        
        let hand = XMPPElement(name: "jitsi_participant_raisedHand")
        presence.addChild(hand)
        
        return presence
    }
    
    private func updatePresence(type: String? = nil, to: XMPPJID? = nil) {
        guard let room = self.roomName, let myJID = self.stream.myJID?.full else {
            self.logger.log("Not sending precense to room \(self.roomName ?? "[nil]"). My JID: \(self.stream.myJID?.full ?? "[nil]")")
            return
        }

        let presence = XMPPPresence(type: type)

        presence.addAttribute(withName: "from", stringValue: myJID)
        presence.addAttribute(withName: "to", stringValue: to?.full ?? room)
        self.stream.send(presence)
    }
    
    private func join(conference: DDXMLElement, sender: XMPPStream) -> Bool {
        guard let roomJIDString = conference.attributeStringValue(forName: "room"), let roomJID = XMPPJID(string: roomJIDString) else {
            self.roomJoinedCompletion?(false)
            return false
        }
        self.join(roomJID: roomJID, sender: sender)
        return true
    }
    
    private func join(roomJID: XMPPJID, sender: XMPPStream) {
        let nickname = sender.myJID?.resource?.components(separatedBy: "-").first ?? UUID().uuidString
        self.nickname = nickname
        let storage = XMPPRoomMemoryStorage()!
        let room = XMPPRoom(roomStorage: storage, jid: roomJID)
        room.activate(self.stream)
        room.addDelegate(self, delegateQueue: self.operationQueue)
        room.join(usingNickname: nickname, history: nil, password: nil)
    }
}

