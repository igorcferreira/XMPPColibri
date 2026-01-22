//
//  SignallingServer.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 10/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation
import WebRTC

//MARK: Public support types
public enum CallUser {
    case user(name: String, email: String, id: String)
    case group(name: String, id: String)
}

fileprivate enum CallPromiseType {
    case create
    case join
}

fileprivate struct CallPromise {
    var connectionRoom: String {
        //We are removing the `-` from the room name because the app
        //expects the ID to be an UUID string, and the Jitsi server
        //may have problems creating rooms with non-URL characters.
        return self.roomID.replacingOccurrences(of: "-", with: "")
    }
    let roomID: String
    let createCall: Bool
    let user: CallUser
    let type: CallPromiseType
    let connectionType: ConnectionType
    let videoEnabled: Bool
    let completion: (Bool)->Void
}

//MARK: Private support types
fileprivate extension CallUser {
    var contact: CallKitContact {
        switch self {
        case .user(let name, let email, let id):
            return .user(email: email, name: name, id: id)
        case .group(let name, let id):
            return .generic(name: name, id: id)
        }
    }
}

//MARK: CallManager class

/// The CallManager is the object responsible to manage the state of the calls.
public class CallManager {
    //MARK: Public state
    
    public let domain: String
    /// Variable used to control the audio mute state
    public var muted: Bool {
        set {
            self.peerSessionControl.muted = newValue
        }
        get {
            return self.peerSessionControl.muted
        }
    }
    
    public var isSpeakerOn: Bool {
        set {
            if newValue != self.peerSessionControl.isSpeakerOn {
                if newValue {
                    self.peerSessionControl.spearkerOn()
                }
                else {
                    self.peerSessionControl.speakerOff()
                }
            }
        }
        get {
            return self.peerSessionControl.isSpeakerOn
        }
    }
    
    public var isCallOwner: Bool {
        return self.communication.roomOwner
    }
    
    public var remoteVideoMuted: Bool {
        self.peerSessionControl.remoteVideoMuted
    }
    public var remoteVideoMuteStateChange: ((Bool) -> Void)? {
        set {
            self.peerSessionControl.remoteVideoMuteStateChange = newValue
        }
        get {
            self.peerSessionControl.remoteVideoMuteStateChange
        }
    }
    
    //MARK: Private state
    private let username: String
    private let conferencePrefix: String
    private let focusDomain: String
    private let communication: SignalingCommunication
    private let peerSessionControl: SessionControl
    private let callKitInteractor: CallKitInteractor
    private var users = Set<String>()
    private var pendingCalls = [String: CallPromise]()
    private var observers = [CallManagerObserver]()
    private var communicationState: CallManagerState {
        return self.communication.connected ? .connected : .disconnected
    }
    private(set) public var state: CallManagerState = .disconnected {
        didSet {
            self.notifyStateChanged(on: self, to: self.state)
        }
    }
    private var dataChannelHandler: DataChannelHandler?
    private var nextCall: CallPromise?
    private let managerQueue = DispatchQueue(label: "com.futureworkshops.CallManager.Queue", qos: .background)
    private let logger: Logger
    private let maxResolution: VideoResolution
    
    //MARK: Public
    
    /// This is the default initializer of the `CallManager` object.
    /// - Parameters:
    ///   - application: This is the name of the application. It will displayed on CallKit integration
    ///   - domain: XMPP Domain used to communicate with the Jicofo server
    ///   - username: This will be name displayed to the other users in the room.
    ///   - focusUser: This is the expected name of the Jicofo user in the XMPP domain. By default, the value is "focus"
    ///   - server: IP/domain of the XMPP server
    ///   - port: Port used for the XMPP communication
    ///   - iceServers: List of STUN servers. Important: This needs to match the JVB server configuration.
    ///   - focusDomain: Domain used to create new rooms on Jicofo server. If nil, the value used will be focus.domain
    ///   - conferencePrefix: Prefix used when requesting a new room to the Jicofo server. If nil, the value used will be "muc."
    ///   - clientID: This will be the default ID used to communicate with XMPP server. If nil, the value will be a new UUID string
    public init(application: String, domain: String, username: String? = nil, focusUser: String = "focus", server: String, port: UInt16, iceServers: [String], maxResolution: VideoResolution, focusDomain: String? = nil, conferencePrefix: String = "muc.", clientID: String = UUID().uuidString) {
        let logger = Logger()
        self.logger = logger
        self.domain = domain
        self.communication = SignalingCommunication(username: username, focusUser: focusUser, server: server, port: port, logger: logger)
        self.conferencePrefix = conferencePrefix
        self.focusDomain = focusDomain ?? "focus.\(domain)"
        self.username = clientID
        self.peerSessionControl = SessionControl(iceServers: iceServers, communication: communication, logger: logger)
        self.callKitInteractor = CallKitInteractor(applicationName: application, videoEnabled: false, logger: logger)
        self.maxResolution = maxResolution
        self.communication.delegate = self
        self.callKitInteractor.delegate = self
        self.peerSessionControl.delegate = self
    }
    
    
    /// This method is used to open a connection with the XMPP server.
    /// It needs to be called before trying to join a room.
    /// - Parameter completion: Report of the end of the process.
    public func connect(completion: @escaping (Bool)->Void) {
        
        guard self.state == .disconnected else {
            completion(true)
            return
        }
        
        let fullusername = "\(self.username)@\(self.domain)/\(UUID().uuidString)"
        self.state = .connecting
        self.communication.connect(username: fullusername) { [weak self] result in
            self?.update(state: result ? .connected : .disconnected)
            completion(result)
        }
    }
    
    public func stopCaptureLocalVideo() {
        self.peerSessionControl.stopCaptureLocalVideo()
    }
    
    public func resumeCaptureLocalVideo() {
        self.peerSessionControl.resumeCaptureLocalVideo(maxResolution: self.maxResolution)
    }
    
    /// Helper method used to fetch an UIView configured to display the video
    /// that is being sent to the server.
    /// - Parameter frame: The desired pre-specified frame of the view
    public func buildLocalVideoView(frame: CGRect?) -> UIView {
        #if arch(arm64)
            // Using metal (arm64 only)
            let localRenderer = RTCMTLVideoView(frame: frame ?? CGRect.zero)
            localRenderer.videoContentMode = .scaleAspectFill
        #else
            // Using OpenGLES for the rest
            let localRenderer = RTCEAGLVideoView(frame: frame ?? CGRect.zero)
        #endif
        self.peerSessionControl.setLocal(renderer: localRenderer, maxResolution: self.maxResolution)
        return localRenderer
    }
    
    
    /// Helper method used to create an UIView that will display the video stream
    /// that comes from the server.
    ///
    /// **IMPORTANT: Calling this method before a connection is done will return a view without a stream associated to it**
    ///
    /// - Parameter frame: The desired pre-specified frame of the view
    public func buildRemoteVideoView(frame: CGRect?) -> UIView {
        #if arch(arm64)
            // Using metal (arm64 only)
            let remoteRenderer = RTCMTLVideoView(frame: frame ?? CGRect.zero)
            remoteRenderer.videoContentMode = .scaleAspectFill
        #else
            let remoteRenderer = RTCEAGLVideoView(frame: frame ?? CGRect.zero)
        #endif
        self.peerSessionControl.setRemote(renderer: remoteRenderer)
        return remoteRenderer
    }
    
    public func destroyRemoteVideoView(_ remoteRenderer: UIView) {
        guard let remoteRenderer = remoteRenderer as? RTCVideoRenderer else { return }
        self.peerSessionControl.removeRemote(renderer: remoteRenderer)
    }
    
    public func destroyLocalView(_ localRenderer: UIView) {
        guard let localRenderer = localRenderer as? RTCVideoRenderer else { return }
        self.peerSessionControl.removeLocal(renderer: localRenderer)
    }
    
    /// This method disconnects from any conference, and closes the connection
    /// to the XMPP server.
    public func disconnect() {
        self.callKitInteractor.stopCalls()
        self.peerSessionControl.disconnect()
        self.communication.disconnect(session: self.peerSessionControl.sid)
        self.users.removeAll()
        self.update(state: self.communicationState)
    }
    
    /// This method disconnects from any conference., while leaving the XMPP connection open.
    public func leaveConference() {
        self.communication.leaveRoom(session: self.peerSessionControl.sid)
        self.callKitInteractor.stopCalls()
        self.peerSessionControl.disconnect()
        self.users.removeAll()
        self.update(state: self.communicationState)
    }
    
    /// This method can be used to start a new room, in the case
    /// where the app is not aware of an open call room.
    /// - Parameters:
    ///   - room: ID of the room. This will be used to compose the room URL
    ///   - user: Informations about the user that should be at the other end of the call
    ///   - videoEnabled: Indication if we should start a call with video enabled or not
    ///   - type: Indication if the call will be on P2P or using Jitsi room. Default: P2P
    ///   - completion: Block that will be called to report the end of the operation
    public func create(room: String, user: CallUser, videoEnabled: Bool, type: ConnectionType = .p2p(caller: true), completion: @escaping (Bool)->Void) {
        self.create(room: room, createCall: true, user: user, videoEnabled: videoEnabled, type: type, completion: completion)
    }
    
    /// This method can be used to create an incoming call UI, notifying the manager that a call was started from outside.
    /// - Parameters:
    ///   - room: ID of the room. This will be used to compose the room URL
    ///   - user: Informations about the user that should be at the other end of the call
    ///   - videoEnabled: Indication if we should start a call with video enabled or not
    ///   - type: Indication if the call will be on P2P or using Jitsi room. Default: P2P
    ///   - completion: Block that will be called to report the end of the operation
    public func notify(room: String, user: CallUser, videoEnabled: Bool, type: ConnectionType = .p2p(caller: false), completion: @escaping () -> Void) {
        let contact: CallKitContact = user.contact
        let id = self.callKitInteractor.notifyIncomingCall(from: contact, id: UUID(uuidString: room), completion: completion)
        self.pendingCalls[id] = CallPromise(roomID: room, createCall: false, user: user, type: .join, connectionType: type, videoEnabled: videoEnabled, completion: { _ in })
    }
    
    public func finishCall(room: String, user: CallUser, completion: @escaping () -> Void) {
        defer {
            completion()
        }
        
        let contact: CallKitContact = user.contact
        guard let callId = self.callKitInteractor.dropCall(id: contact.id) else {
            return
        }
        self.pendingCalls.removeValue(forKey: callId)
        if self.communication.roomName == room {
            self.disconnect()
        }
    }
    
    
    /// This method can be used to join a pre-existing call room.
    /// - Parameters:
    ///   - room: ID of the room. This will be used to compose the room URL
    ///   - user: Informations about the user that should be at the other end of the call
    ///   - videoEnabled: Indication if we should start a call with video enabled or not
    ///   - type: Indication if the call will be on P2P or using Jitsi room. Default: P2P
    ///   - completion: Block that will be called to report the end of the operation
    public func join(room: String, user: CallUser, videoEnabled: Bool, type: ConnectionType = .p2p(caller: false), completion: @escaping (Bool)->Void) {
        self.join(room: room, createCall: true, user: user, videoEnabled: videoEnabled, type: type, completion: completion)
    }
    
    
    /// This method helps with the handling on starting a call from contacts app
    /// - Parameters:
    ///   - userActivity: The user activiy passed on continue, or finish launch
    ///   - videoEnabled: Indication if we should start a call with video enabled or not
    ///   - room: A name that will be used as room. The default value is an UUID
    @discardableResult public func handle(userActivity: NSUserActivity, videoEnabled: Bool, room: String = UUID().uuidString) -> Bool {
        guard let user = userActivity.startCallHandle else {
            return false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.create(room: room, user: user, videoEnabled: videoEnabled, completion: { _ in })
        }
        return true
    }
    
    public func add(_ delegate: CallManagerDelegate) {
        self.observers.append(CallManagerObserver(delegate: delegate))
    }
    
    public func remove<T: CallManagerDelegate>(_ delegate: T) where T: Equatable {
        self.pruneObservers()
        self.managerQueue.sync { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.observers.removeAll { (observer) -> Bool in
                guard let validDelegate = observer.delegate as? T else { return false }
                return validDelegate == delegate
            }
        }
    }
    
    //MARK: Private
    private func create(room: String, createCall: Bool, user: CallUser, videoEnabled: Bool, type: ConnectionType, completion: @escaping (Bool)->Void) {
        self.buildCallPromise(room: room, createCall: createCall, user: user, type: .create, connectionType: type, videoEnabled: videoEnabled, completion: completion)
    }
    
    private func buildCallPromise(room: String, createCall: Bool, user: CallUser, type: CallPromiseType, connectionType: ConnectionType, videoEnabled: Bool, completion: @escaping (Bool)->Void) {
        let promise = CallPromise(roomID: room, createCall: createCall, user: user, type: type, connectionType: connectionType, videoEnabled: videoEnabled, completion: completion)
        switch self.state {
        case .disconnected:
            self.nextCall?.completion(false)
            self.nextCall = promise
            self.connect(completion: { [weak self] success in
                self?.execute(promise: promise)
            })
        case .connecting:
            self.nextCall?.completion(false)
            self.nextCall = promise
        case .connected:
            self.execute(promise: promise)
        case .joiningConference, .conference:
            completion(false)
        }
    }
    
    private func execute(promise: CallPromise) {
        switch promise.type {
        case .join:
            self.executeJoin(promise: promise, createCall: promise.createCall, user: promise.user, completion: promise.completion)
        case .create:
            self.executeCreate(promise: promise, createCall: promise.createCall, user: promise.user, completion: promise.completion)
        }
        self.nextCall = nil
    }
    
    private func executeCreate(promise: CallPromise, createCall: Bool, user: CallUser, completion: @escaping (Bool)->Void) {
        let cleanRoomName = promise.connectionRoom
        let jid = "\(cleanRoomName)@\(self.conferencePrefix)\(self.domain)"
        let nickname = UUID().uuidString.lowercased().components(separatedBy: "-").first!
        if createCall {
            let contact: CallKitContact = user.contact
            let id = self.callKitInteractor.startcall(to: contact, id: UUID(uuidString: promise.roomID))
            self.pendingCalls[id] = promise
        }
        self.state = .joiningConference
        self.communication.create(roomName: jid, nickname: nickname, focusDomain: self.focusDomain, type: promise.connectionType) { [weak self] result in
            if !result { self?.update(state: .connected) }
            completion(result)
        }
    }
    
    private func join(room: String, createCall: Bool, user: CallUser, videoEnabled: Bool, type: ConnectionType, completion: @escaping (Bool)->Void) {
        self.buildCallPromise(room: room, createCall: createCall, user: user, type: .join, connectionType: type, videoEnabled: videoEnabled, completion: completion)
    }
    
    private func executeJoin(promise: CallPromise, createCall: Bool, user: CallUser, completion: @escaping (Bool)->Void) {
        let cleanRoomName = promise.connectionRoom
        self.state = .joiningConference
        
        if createCall {
            let contact: CallKitContact = user.contact
            let id = self.callKitInteractor.startcall(to: contact, id: UUID(uuidString: promise.roomID))
            self.pendingCalls[id] = promise
        }
        
        self.communication.join(roomName: cleanRoomName, domain: "\(self.conferencePrefix)\(self.domain)", type: promise.connectionType) { [weak self] result in
            if !result { self?.update(state: .connected) }
            completion(result)
        }
    }
    
    private func pruneObservers() {
        self.managerQueue.sync { [weak self] in
            guard let strongSelf = self else { return }
            var cleanup = strongSelf.observers
            cleanup.removeAll  { $0.delegate == nil }
            strongSelf.observers = cleanup
        }
    }
    
    private func notifyAnswerCall(with: CallUser, roomID: String, videoEnabled: Bool) {
        self.pruneObservers()
        self.managerQueue.sync { [weak self] in
            self?.observers.forEach({ $0.answerCall(with: with, roomID: roomID, videoEnabled: videoEnabled) })
        }
    }
    
    private func notifyServerHasUser(update: UserUpdate) {
        self.pruneObservers()
        self.managerQueue.sync { [weak self] in
            self?.observers.forEach({ $0.serverHasUser(update: update) })
        }
    }
    
    private func notifyStateChanged(on: CallManager, to: CallManagerState) {
        self.pruneObservers()
        self.managerQueue.sync { [weak self] in
            self?.observers.forEach({ $0.stateChanged(on: on, to: to) })
        }
    }
    
    private func notifyDropCall(with: CallUser, roomID: String) {
        self.pruneObservers()
        self.managerQueue.sync { [weak self] in
            self?.observers.forEach({ $0.dropCall(with: with, roomID: roomID) })
        }
    }
}

//MARK: - SessionControlDelegate
extension CallManager: SessionControlDelegate {
    func update(state: CallManagerState) {
        guard state != self.state else {
            return
        }
        
        self.state = state
        
        if state == .connected, let nextCall = self.nextCall {
            self.execute(promise: nextCall)
            self.nextCall = nil
        } else if state == .disconnected {
            self.nextCall = nil
        }
    }
}

//MARK: - CallKitInteractorDelegate
extension CallManager: CallKitInteractorDelegate {
    func switchedMute(call: String, muted: Bool) {
        self.muted = muted
    }
    
    func activate(session: AVAudioSession) {
        self.peerSessionControl.activate(session: session)
    }
    
    func deactivate(session: AVAudioSession) {
        self.peerSessionControl.deactivate(session: session)
    }
    
    func answered(call: String, completion: @escaping (Bool)->Void) {
        guard let promise = self.pendingCalls[call] else {
            completion(false)
            return
        }

        self.connect(completion: { [weak self] success in
            guard success else {
                completion(false)
                return
            }
            
            guard let strongSelf = self else {
                completion(false)
                return
            }
            
            strongSelf.join(room: promise.roomID, createCall: promise.createCall, user: promise.user, videoEnabled: promise.videoEnabled, type: promise.connectionType, completion: { (success) in
                completion(success)
            })
            strongSelf.notifyAnswerCall(with: promise.user, roomID: promise.roomID, videoEnabled: promise.videoEnabled)
        })
    }
    
    func dropped(call: String, completion: @escaping ()->Void) {
        if let call = self.pendingCalls.removeValue(forKey: call) {
            self.communication.leaveRoom(session: self.peerSessionControl.sid)
            self.notifyDropCall(with: call.user, roomID: call.roomID)
            self.peerSessionControl.disconnect()
            completion()
        } else {
            completion()
        }
    }
}

//MARK: - SignalingCommunicationDelegate
extension CallManager: SignalingCommunicationDelegate {
    func requestOffer(session: String, completion: @escaping (Result<String, Error>) -> Void) {
        self.peerSessionControl.requestOffer(session: session, completion: completion)
    }
    
    func received(offer: String, focus: Bool, session: String, completion: @escaping (_ answer: String)->Void) {
        self.peerSessionControl.setOffer(offer: offer, session: session, completion: completion)
    }
    
    func received(answer: String, focus: Bool, session: String) {
        self.peerSessionControl.setAnswer(answer: answer, focus: focus, session: session)
    }
    
    func changedOwnership(isOwner: Bool) {
        self.logger.log("\(isOwner ? "Become" : "Gave up on being") owner")
    }
    
    func received(candidate: String, mid: String, index: Int32, session: String) {
        let iceCandidate = RTCIceCandidate(sdp: candidate, sdpMLineIndex: index, sdpMid: mid)
        self.peerSessionControl.add(iceCandidate, session: session)
    }
    
    func userDidJoin(userId: String, information: UserInformation?) {
        guard userId != self.communication.nickname else { return }
        guard userId != self.communication.focusUser else { return }
        guard !self.users.contains(userId) else { return }
        
        self.users.insert(userId)
        if let information = information, self.users.count == 1 {
            self.communication.initiateNewSession(peer: information.username)
        }
        self.notifyServerHasUser(update: .joined(userId: userId, information: information))
    }
    func userDidLeft(userId: String, information: UserInformation?) {
        self.users.remove(userId)
        if self.users.isEmpty {
            self.leaveConference()
        }
        self.notifyServerHasUser(update: .left(userId: userId, information: information))
    }
    func userUpdatedInformation(userId: String, information: UserInformation?) {
        self.notifyServerHasUser(update: .updated(userId: userId, information: information))
    }
    func leftRoom() {
        self.update(state: self.communicationState)
    }
    
    func disconnected() {
        self.update(state: .disconnected)
    }
    
    func finishedRenegotiation() {
        self.peerSessionControl.finishedRenegotiation()
    }
    
    func joinedRoom() {}
}
