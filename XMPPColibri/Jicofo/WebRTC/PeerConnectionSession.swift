//
//  WebRTCClient.swift
//  WebRTC
//
//  Created by Stasel on 20/05/2018.
//  Copyright © 2018 Stasel. All rights reserved.
//
//  Source: https://github.com/stasel/WebRTC-iOS

import Foundation
import WebRTC

protocol PeerConnectionSessionDelegate: class {
    func peerConnectionSession(_ client: PeerConnectionSession, didDiscoverLocalCandidate candidate: RTCIceCandidate)
    func peerConnectionSession(_ client: PeerConnectionSession, didChangeConnectionState state: RTCPeerConnectionState)
    func peerConnectionSessionDidOpenDataChannel(_ client: PeerConnectionSession)
    func peerConnectionSessionDidCloseDataChannel(_ client: PeerConnectionSession)
    func peerConnectionSession(_ client: PeerConnectionSession, didReceiveData data: Data)
}

final class PeerConnectionSession: NSObject {
    
    // The `RTCPeerConnectionFactory` is in charge of creating new RTCPeerConnection instances.
    // A new RTCPeerConnection should be created every new call, but the factory is shared.
    private static let factory: RTCPeerConnectionFactory = {
        RTCInitFieldTrialDictionary(["WebRTC-Audio-iOS-Holding": kRTCFieldTrialEnabledValue])
        let videoEncoderFactory = RTCDefaultVideoEncoderFactory()
        let videoDecoderFactory = RTCDefaultVideoDecoderFactory()
        return RTCPeerConnectionFactory(encoderFactory: videoEncoderFactory, decoderFactory: videoDecoderFactory)
    }()
    
    private let mediaConstraints = [kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue,
                                    kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueTrue,
                                    kRTCMediaConstraintsVoiceActivityDetection: kRTCMediaConstraintsValueTrue,
                                    kRTCMediaConstraintsIceRestart: kRTCMediaConstraintsValueTrue]
    
    weak var delegate: PeerConnectionSessionDelegate?
    private let peerConnection: RTCPeerConnection
    private let rtcAudioSession =  RTCAudioSession.sharedInstance()
    private let audioQueue = DispatchQueue(label: "audio")
    private var videoCapturer: RTCVideoCapturer?
    private var localAudioTrack: RTCAudioTrack?
    private var localVideoTrack: RTCVideoTrack?
    private var remoteVideoTrack: RTCVideoTrack? {
        return self.remoteStreams
            .flatMap({ $0.videoTracks })
            .filter({ $0.isEnabled })
            .last
    }
    private var remoteAudioTrack: RTCAudioTrack? {
        return self.remoteStreams
            .flatMap({ $0.audioTracks })
            .filter({ $0.isEnabled })
            .last
    }
    private var remoteDataChannel: RTCDataChannel?
    
    private var remoteStreams = [RTCMediaStream]()
    
    private(set) var videoMuted: Bool = false {
        didSet {
            self.videoMuteStateChange?(self.videoMuted)
        }
    }
    private lazy var trackMuteDetector = TrackMuteDetector { [weak self] (muted) in
        self?.videoMuted = muted
    }
    var videoMuteStateChange: ((Bool) -> Void)?
    
    var state: RTCPeerConnectionState {
        return self.peerConnection.connectionState
    }
    
    var isSpeakerOn: Bool {
        let currentRoute = self.rtcAudioSession.currentRoute
        let speaker = currentRoute.outputs.first(where: { $0.portType == AVAudioSession.Port.builtInSpeaker })
        return speaker != nil
    }
    
    var tracks: [RTCMediaStreamTrack] {
        return [self.localVideoTrack, self.localAudioTrack].compactMap({ $0 })
    }

    @available(*, unavailable)
    override init() {
        fatalError("WebRTCClient:init is unavailable")
    }
    
    let logger: Logger
    
    required init(iceServers: [String], delegate: PeerConnectionSessionDelegate? = nil, logger: Logger) {
        let config = RTCConfiguration()
        config.iceServers = [RTCIceServer(urlStrings: iceServers)]
        
        //Using plan b because it is required by Jitsi
        config.sdpSemantics = .planB
        config.rtcpMuxPolicy = .require
        // gatherContinually will let WebRTC to listen to any network changes and send any new candidates to the other client
        config.continualGatheringPolicy = .gatherContinually
        
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil,
                                              optionalConstraints: ["DtlsSrtpKeyAgreement":kRTCMediaConstraintsValueTrue])
        self.peerConnection = PeerConnectionSession.factory.peerConnection(with: config, constraints: constraints, delegate: nil)
        self.logger = logger
        super.init()
        self.createMediaSenders()
        self.configureAudioSession()
        self.peerConnection.delegate = self
        self.delegate = delegate
    }
    
    // MARK: Signaling
    func offer(completion: @escaping (Result<RTCSessionDescription, Error>) -> Void) {
        let constrains = RTCMediaConstraints(mandatoryConstraints: self.mediaConstraints,
                                             optionalConstraints: nil)
        
        self.peerConnection.offer(for: constrains) { [weak self] (sdp, error) in
            
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let sdp = sdp else {
                //This is a weird scenario. We don't have an error, not a sdp.
                //That is why completion is not called
                return
            }
            
            self?.peerConnection.setLocalDescription(sdp, completionHandler: { (error) in
                if let error = error {
                    completion(.failure(error))
                } else {
                    completion(.success(sdp))
                }
            })
        }
    }
    
    func answer(completion: @escaping (_ sdp: RTCSessionDescription) -> Void)  {
        let constrains = RTCMediaConstraints(mandatoryConstraints: self.mediaConstraints,
                                             optionalConstraints: nil)
        self.peerConnection.answer(for: constrains) { [weak self] (sdp, error) in
            guard let sdp = sdp else {
                return
            }
            
            self?.peerConnection.setLocalDescription(sdp, completionHandler: { (error) in
                completion(sdp)
            })
        }
    }
    
    func set(remoteSdp: RTCSessionDescription, completion: @escaping (Error?) -> ()) {
        self.peerConnection.setRemoteDescription(remoteSdp, completionHandler: completion)
    }
    
    func set(remoteCandidate: RTCIceCandidate) {
        self.peerConnection.add(remoteCandidate)
    }
    
    func disconnect() {
        self.peerConnection.close()
    }
    
    // MARK: Media
    func startCaptureLocalVideo(renderer: RTCVideoRenderer, maxResolution: VideoResolution) {
        self.startCaptureLocalVideo(videoResolution: maxResolution)
        self.localVideoTrack?.add(renderer)
    }
    
    func stopCaptureLocalVideo(renderer: RTCVideoRenderer) {
        self.stopCaptureLocalVideo()
        self.localVideoTrack?.remove(renderer)
    }
    
    func stopCaptureLocalVideo() {
        guard let capturer = self.videoCapturer as? RTCCameraVideoCapturer else {
            return
        }
        capturer.stopCapture { [weak self] in
            self?.logger.log("Stopped capturing local video")
        }
    }
    
    func startCaptureLocalVideo(videoResolution: VideoResolution) {
        guard let capturer = self.videoCapturer as? RTCCameraVideoCapturer else {
            return
        }
        
        guard let frontCamera = RTCCameraVideoCapturer.captureDevices()
            .first(where: { $0.position == .front }) else { return }
        
        let cleanFormats = RTCCameraVideoCapturer.supportedFormats(for: frontCamera).filter({
            //Filtering the formats that are heigher than the maxSize of the desired video resolution.
            //This is done for performance, so we don't stream 4K-like content.
            CGFloat(CMVideoFormatDescriptionGetDimensions($0.formatDescription).width) <= videoResolution.maxSize.width &&
            CGFloat(CMVideoFormatDescriptionGetDimensions($0.formatDescription).height) <= videoResolution.maxSize.height &&
            //Looking for a resolution that can AT LEAST the stream FPS.
            //We are accepting a higher FPS because it would have a better preview, and frames to spare during stream.
            $0.videoSupportedFrameRateRanges.first(where: { UInt($0.maxFrameRate) >= videoResolution.streamFPS }) != nil
        }).sorted(by: { (f1, f2) -> Bool in
            let width1 = CMVideoFormatDescriptionGetDimensions(f1.formatDescription).width
            let width2 = CMVideoFormatDescriptionGetDimensions(f2.formatDescription).width
            return width1 < width2
        })
        
        // choose highest res
        guard let format = cleanFormats.last else {
            return
        }

        self.logger.log("Opening camera with format: \(format)")
        
        capturer.startCapture(with: frontCamera,
                              format: format,
                              fps: Int(videoResolution.streamFPS))
    }
    
    func renderRemoteVideo(to renderer: RTCVideoRenderer) {
        guard let track = self.remoteVideoTrack else { return }
        track.add(renderer)
        track.add(self.trackMuteDetector)
        self.trackMuteDetector.start()
    }
    
    func stopRenderingRemoteVideo(renderer: RTCVideoRenderer) {
        guard let track = self.remoteVideoTrack else { return }
        self.trackMuteDetector.dispose()
        track.remove(renderer)
        track.remove(self.trackMuteDetector)
    }
    
    func activate(session: AVAudioSession) {
        self.rtcAudioSession.useManualAudio = true
        self.rtcAudioSession.isAudioEnabled = false
        self.rtcAudioSession.audioSessionDidActivate(session)
        self.rtcAudioSession.isAudioEnabled = true
    }
    
    func deactivate(session: AVAudioSession) {
        self.rtcAudioSession.audioSessionDidDeactivate(session)
    }
    
    func callRemoteStats(completion: @escaping (_ audio: [String: String], _ video: [String: String]) -> Void) {
        guard let audioTrack = self.remoteAudioTrack,
            let videoTrack = self.remoteVideoTrack else {
                completion([:], [:])
             return
        }
        self.handleStats(audioTrack: audioTrack, videoTrack: videoTrack, completion: completion)
    }
    
    func callLocalStats(completion: @escaping (_ audio: [String: String], _ video: [String: String]) -> Void) {
        guard let audioTrack = self.localAudioTrack,
            let videoTrack = self.localVideoTrack else {
                completion([:], [:])
             return
        }
        self.handleStats(audioTrack: audioTrack, videoTrack: videoTrack, completion: completion)
    }
    
    private func handleStats(audioTrack: RTCAudioTrack, videoTrack: RTCVideoTrack, completion: @escaping (_ audio: [String: String], _ video: [String: String]) -> Void) {
        self.peerConnection.stats(for: audioTrack, statsOutputLevel: .debug) { [weak self] (audioReports) in
            guard let strongSelf = self else {
                completion([:], [:])
                return
            }
            let audio = audioReports.toJSON()
            strongSelf.peerConnection.stats(for: videoTrack, statsOutputLevel: .debug) { (videoReports) in
                let video = videoReports.toJSON()
                completion(audio, video)
            }
        }
    }
    
    private func configureAudioSession() {
        
        let configuration = RTCAudioSessionConfiguration()
        configuration.category = AVAudioSession.Category.playAndRecord.rawValue
        configuration.categoryOptions = [AVAudioSession.CategoryOptions.allowBluetooth, AVAudioSession.CategoryOptions.allowAirPlay]
        configuration.mode = AVAudioSession.Mode.voiceChat.rawValue
        
        DispatchQueue.main.async { [weak self] in
            guard let strongSelf = self else { return }
            let isActive = strongSelf.rtcAudioSession.isActive
            strongSelf.rtcAudioSession.lockForConfiguration()
            do {
                try strongSelf.rtcAudioSession.setConfiguration(configuration, active: isActive)
            } catch let error {
                strongSelf.logger.log("Error changeing AVAudioSession category: \(error)")
            }
            strongSelf.rtcAudioSession.unlockForConfiguration()
        }
    }
    
    private func createMediaSenders() {
        let streamId = UUID().uuidString
        let stream = PeerConnectionSession.factory.mediaStream(withStreamId: streamId)
        
        // Audio
        let audioTrack = self.createAudioTrack()
        self.localAudioTrack = audioTrack
        stream.addAudioTrack(audioTrack)
        
        // Video
        let videoTrack = self.createVideoTrack()
        self.localVideoTrack = videoTrack
        stream.addVideoTrack(videoTrack)
        
        self.peerConnection.add(stream)
    }
    
    func sendData(_ data: Data) {
        let buffer = RTCDataBuffer(data: data, isBinary: true)
        self.remoteDataChannel?.sendData(buffer)
    }
    
    private func createAudioTrack() -> RTCAudioTrack {
        let audioConstrains = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let audioSource = PeerConnectionSession.factory.audioSource(with: audioConstrains)
        let audioTrack = PeerConnectionSession.factory.audioTrack(with: audioSource, trackId: UUID().uuidString)
        return audioTrack
    }
    
    private func createVideoTrack() -> RTCVideoTrack {
        let videoSource = PeerConnectionSession.factory.videoSource()
        
        #if targetEnvironment(simulator)
        self.videoCapturer = RTCFileVideoCapturer(delegate: videoSource)
        #else
        self.videoCapturer = RTCCameraVideoCapturer(delegate: videoSource)
        #endif
        
        let videoTrack = PeerConnectionSession.factory.videoTrack(with: videoSource, trackId: UUID().uuidString)
        return videoTrack
    }
}

extension PeerConnectionSession: RTCPeerConnectionDelegate {
    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {
        self.logger.log("peerConnection should negotiate")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {
        self.logger.log("peerConnection new signaling state: \(stateChanged)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
        self.logger.log("peerConnection did add stream: \(stream)")
        self.remoteStreams.append(stream)
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {
        self.logger.log("peerConnection did remote stream: \(stream)")
        self.remoteStreams.removeAll(where: { $0.streamId == stream.streamId })
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {
        self.logger.log("peerConnection new gathering state: \(newState)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {
        self.logger.log("peerConnection did remove candidate(s)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        self.logger.log("peerConnection new ice candidate state: \(newState)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        self.logger.log("peerConnection new connection state: \(newState)")
        self.delegate?.peerConnectionSession(self, didChangeConnectionState: newState)
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        self.logger.log("peerConnection new candidate: \(candidate)")
        self.delegate?.peerConnectionSession(self, didDiscoverLocalCandidate: candidate)
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {
        self.logger.log("peerConnection did open data channel")
        self.remoteDataChannel = dataChannel
    }
}

// MARK:- Audio control
extension PeerConnectionSession {
    func muteAudio() {
        self.setAudioEnabled(false)
    }
    
    func unmuteAudio() {
        self.setAudioEnabled(true)
    }
    
    // Fallback to the default playing device: headphones/bluetooth/ear speaker
    func speakerOff() {
        self.audioQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            
            self.rtcAudioSession.lockForConfiguration()
            do {
                try self.rtcAudioSession.setCategory(AVAudioSession.Category.playAndRecord.rawValue)
                try self.rtcAudioSession.overrideOutputAudioPort(.none)
            } catch let error {
                self.logger.log("Error setting AVAudioSession category: \(error)")
            }
            self.rtcAudioSession.unlockForConfiguration()
        }
    }
    
    // Force speaker
    func speakerOn() {
        self.audioQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            
            self.rtcAudioSession.lockForConfiguration()
            do {
                try self.rtcAudioSession.setCategory(AVAudioSession.Category.playAndRecord.rawValue)
                try self.rtcAudioSession.overrideOutputAudioPort(.speaker)
            } catch let error {
                self.logger.log("Couldn't force audio to speaker: \(error)")
            }
            self.rtcAudioSession.unlockForConfiguration()
        }
    }
    
    private func setAudioEnabled(_ isEnabled: Bool) {
        self.localAudioTrack?.isEnabled = isEnabled
    }
}

extension PeerConnectionSession: RTCDataChannelDelegate {
    func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
        self.logger.log("dataChannel did change state: \(dataChannel.readyState)")
        switch dataChannel.readyState {
        case .open:
            self.delegate?.peerConnectionSessionDidOpenDataChannel(self)
        case .closed:
            self.delegate?.peerConnectionSessionDidCloseDataChannel(self)
        case .closing, .connecting: break
        @unknown default: break
        }
    }
    
    func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        self.delegate?.peerConnectionSession(self, didReceiveData: buffer.data)
    }
}
