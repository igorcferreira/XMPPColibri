//
//  SessionControl.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 23/01/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation
import WebRTC

protocol SessionControlDelegate: class {
    func update(state: CallManagerState)
}

class SessionControl {
    
    let iceServers: [String]
    private let communication: SignalingCommunication
    private(set) var peerConnectionSession: PeerConnectionSession
    private var focusDataHandler: DataChannelHandler?
    private(set) var sid: String?
    weak var delegate: SessionControlDelegate?
    
    var isSpeakerOn: Bool {
        return self.peerConnectionSession.isSpeakerOn
    }
    
    var muted: Bool {
        set {
            if newValue != self.communication.audioMuted {
                if newValue {
                    self.peerConnectionSession.muteAudio()
                } else {
                    self.peerConnectionSession.unmuteAudio()
                }
            }
            self.communication.audioMuted = newValue
        }
        get {
            return self.communication.audioMuted
        }
    }
    var remoteVideoMuted: Bool {
        self.peerConnectionSession.videoMuted
    }
    var remoteVideoMuteStateChange: ((Bool) -> Void)? {
        set {
            self.peerConnectionSession.videoMuteStateChange = newValue
        }
        get {
            self.peerConnectionSession.videoMuteStateChange
        }
    }
    private var addedSources: Bool = false
    let logger: Logger
    
    init(iceServers: [String], communication: SignalingCommunication, logger: Logger) {
        self.iceServers = iceServers
        self.communication = communication
        self.logger = logger
        self.peerConnectionSession = PeerConnectionSession(iceServers: iceServers, logger: logger)
        self.peerConnectionSession.delegate = self
        self.sid = nil
    }
    
    func setOffer(offer: String, session: String, completion: @escaping (String)->Void) {
        let connection = self.peerConnectionSession
        self.sid = session
        
        let remoteSDP = RTCSessionDescription(type: .offer, sdp: offer)
        connection.set(remoteSdp: remoteSDP) { [weak self] (error) in
            if let error = error {
                self?.logger.log("WebRTC error on offer: \(error)")
            } else {
                self?.logger.log("Success creating offer")
            }
            self?.peerConnectionSession.answer(completion: { (sdp) in
                completion(sdp.sdp)
            })
        }
    }
    
    func requestOffer(session: String, completion: @escaping (Result<String, Error>)->Void) {
        let connection = self.peerConnectionSession
        self.sid = session
        
        connection.offer { (result) in
            switch result {
            case .success(let description):
                completion(.success(description.sdp))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    func setAnswer(answer: String, focus: Bool, session: String) {
        guard session == self.sid else { return }
        let connection = self.peerConnectionSession
        
        let remoteSDP = RTCSessionDescription(type: .answer, sdp: answer)
        connection.set(remoteSdp: remoteSDP) { [weak self] (error) in
            if let error = error {
                self?.logger.log("WebRTC error on answer: \(error)")
            } else {
                self?.logger.log("Success configuring answer")
            }
        }
    }
    
    func finishedRenegotiation() {
        self.addedSources = true
        if self.peerConnectionSession.state == .connected {
            self.delegate?.update(state: .conference)
        }
    }
    
    func add(_ candidate: RTCIceCandidate, session: String) {
        guard session == self.sid else { return }
        self.peerConnectionSession.set(remoteCandidate: candidate)
    }
    
    func activate(session: AVAudioSession) {
        self.peerConnectionSession.activate(session: session)
    }
    
    func deactivate(session: AVAudioSession) {
        self.peerConnectionSession.deactivate(session: session)
    }
    
    func stopCaptureLocalVideo() {
        self.peerConnectionSession.stopCaptureLocalVideo()
    }
    
    func resumeCaptureLocalVideo(maxResolution: VideoResolution) {
        self.peerConnectionSession.startCaptureLocalVideo(videoResolution: maxResolution)
    }
    
    func setRemote(renderer: RTCVideoRenderer) {
        self.peerConnectionSession.renderRemoteVideo(to: renderer)
    }
    
    func removeRemote(renderer: RTCVideoRenderer) {
        self.peerConnectionSession.stopRenderingRemoteVideo(renderer: renderer)
    }
    
    func setLocal(renderer: RTCVideoRenderer, maxResolution: VideoResolution) {
        self.peerConnectionSession.startCaptureLocalVideo(renderer: renderer, maxResolution: maxResolution)
    }
    
    func removeLocal(renderer: RTCVideoRenderer) {
        self.peerConnectionSession.stopCaptureLocalVideo(renderer: renderer)
    }
    
    func disconnect() {
        self.peerConnectionSession.disconnect()
        self.sid = nil
        self.addedSources = false
        self.peerConnectionSession = PeerConnectionSession(iceServers: self.iceServers, delegate: self, logger: self.logger)
    }
    
    func spearkerOn() {
        self.peerConnectionSession.speakerOn()
    }
    
    func speakerOff() {
        self.peerConnectionSession.speakerOff()
    }
}

extension SessionControl: PeerConnectionSessionDelegate {
    func peerConnectionSession(_ client: PeerConnectionSession, didDiscoverLocalCandidate candidate: RTCIceCandidate) {
        guard client == self.peerConnectionSession, let sid = self.sid else {
            return
        }
        
        let media = candidate.sdpMid
        let sdp = candidate.sdp
        self.communication.update(candidate: sdp, media: media, sid: sid)
    }
    
    func peerConnectionSessionDidOpenDataChannel(_ client: PeerConnectionSession) {
        guard client == self.peerConnectionSession else { return }
        guard let nickname = self.communication.nickname else { return }
        self.focusDataHandler = DataChannelHandler(session: self.peerConnectionSession, nickname: nickname, logger: self.logger)
        self.focusDataHandler?.startStats()
    }
    
    func peerConnectionSessionDidCloseDataChannel(_ client: PeerConnectionSession) {
        guard client == self.peerConnectionSession else { return }
        self.focusDataHandler?.stopStats()
        self.focusDataHandler = nil
    }
    
    func peerConnectionSession(_ client: PeerConnectionSession, didChangeConnectionState state: RTCPeerConnectionState) {
        
        guard client == self.peerConnectionSession else { return }
        
        switch state {
        case .connected:
            self.delegate?.update(state: .conference)
        case .closed, .disconnected, .failed:
            self.delegate?.update(state: self.communication.connected ? .connected : .disconnected)
        case .new: break
        case .connecting:
            self.delegate?.update(state: .connecting)
        @unknown default: break
        }
    }
    
    func peerConnectionSession(_ client: PeerConnectionSession, didReceiveData data: Data) {
        guard client == self.peerConnectionSession else { return }
        self.focusDataHandler?.handle(data)
    }
    
    
}

