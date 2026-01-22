//
//  DataChannelHandler.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 07/01/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation

private extension Dictionary where Key == String, Value == String {
    func asInt(key: String) -> Int? {
        guard let value = self[key] else { return nil }
        return Int(value)
    }
}

private struct RTCStats {
    let audio: [String: String]
    let video: [String: String]
}

private struct ConnectionStats {
    let local: RTCStats
    let remote: RTCStats
}

class DataChannelHandler {
    
    private static let E2E_PING_REQUEST = "e2e-ping-request"
    private static let E2E_PING_RESPONSE = "e2e-ping-response"
    
    let session: PeerConnectionSession
    let nickname: String
    let logger: Logger
    var timer: Timer?
    
    init(session: PeerConnectionSession, nickname: String, logger: Logger) {
        self.session = session
        self.nickname = nickname
        self.logger = logger
    }
    
    deinit {
        self.timer?.invalidate()
    }
    
    func startStats() {
        DispatchQueue.main.async { [weak self] in
            self?.timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] (_) in
                self?.processStats()
            }
        }
    }
    
    func stopStats() {
        self.timer?.invalidate()
        self.timer = nil
    }
    
    func handle(_ message: Data) {
        //Messages from Jicofo/JVB should be a JSON
        guard let dictionary = (try? JSONSerialization.jsonObject(with: message, options: .allowFragments)) as? [String: Any] else {
            return
        }
        
        self.logger.log("Received data: \(dictionary)")
        
        //For now, we only handle messages directed to us
        guard let to = dictionary["to"] as? String, to == self.nickname else { return }
        
        //Jicofo/JVB messages should contain an payload
        guard let payload = dictionary["msgPayload"] as? [String: Any] else { return }
        
        //For now, we only handle ping requests
        guard let type = payload["type"] as? String, type == DataChannelHandler.E2E_PING_REQUEST else { return }
        
        //Every ping request should have an id, and someone to reply to
        guard let requestID = payload["id"] as? Int, let from = dictionary["from"] as? String else { return }
        
        let response = "{\"colibriClass\":\"EndpointMessage\",\"from\":\"\(self.nickname)\",\"to\":\"\(from)\",\"msgPayload\":{\"id\":\(requestID),\"type\":\"\(DataChannelHandler.E2E_PING_RESPONSE)\"}}"
        self.logger.log("Sent data: \(response)")
        guard let responseData = response.data(using: .utf8) else { return }
        self.session.sendData(responseData)
    }
    
    private func processStats() {
        #if DEBUG
        self.session.callLocalStats { [weak self] (audio, video) in
            let local = RTCStats(audio: audio, video: video)
            self?.session.callRemoteStats { [weak self] (audio, video) in
                let remote = RTCStats(audio: audio, video: video)
                self?.process(stats: ConnectionStats(local: local, remote: remote))
            }
        }
        #endif
    }
    
    private func process(stats: ConnectionStats) {
        guard let message = self.map(rtcStats: stats) else { return }
        
        guard let messageData = try? JSONEncoder().encode(message),
            let messageString = String(data: messageData, encoding: .utf8) else {
            return
        }
        
        let response = "{\"colibriClass\": \"EndpointMessage\", \"from\": \"\(self.nickname)\",\"to\":\"\",\"msgPayload\":\(messageString)}"
        
        self.logger.log("Sent data: \(response)")
        
        guard let responseData = response.data(using: .utf8) else { return }
        
        self.session.sendData(responseData)
    }
    
    private func map(rtcStats: ConnectionStats) -> JitsiStatsMessage? {
        guard let audioReceived = rtcStats.remote.audio.asInt(key: "bytesReceived"),
            let audioPacketsReceived = rtcStats.remote.audio.asInt(key: "packetsReceived"),
            let audioPacketsLostWhenReceiving = rtcStats.remote.audio.asInt(key: "packetsLost"),
            let videoReceived = rtcStats.remote.video.asInt(key: "bytesReceived"),
            let videoPacketsReceived = rtcStats.remote.video.asInt(key: "packetsReceived"),
            let videoPacketsLostWhenReceiving = rtcStats.remote.video.asInt(key: "packetsLost") else {
                return nil
        }
        
        guard let audioSent = rtcStats.local.audio.asInt(key: "bytesSent"),
            let audioPacketsSent = rtcStats.local.audio.asInt(key: "packetsSent"),
            let audioPacketsLostWhenSending = rtcStats.local.audio.asInt(key: "packetsLost"),
            let videoSent = rtcStats.local.video.asInt(key: "bytesSent"),
            let videoPacketsSent = rtcStats.local.video.asInt(key: "packetsSent"),
            let videoPacketsLostWhenSending = rtcStats.local.video.asInt(key: "packetsLost") else {
                return nil
        }
        
        let totalPacketSent = videoPacketsSent + audioPacketsSent
        let totalPacketLostWhileSending = videoPacketsLostWhenSending + audioPacketsLostWhenSending
        
        let totalPacketReceived = videoPacketsReceived + audioPacketsReceived
        let totalPacketLostWhileReceiving = videoPacketsLostWhenReceiving + audioPacketsLostWhenReceiving
        
        let quality = ((totalPacketLostWhileSending + totalPacketLostWhileReceiving) / (totalPacketSent + totalPacketReceived)) * 100
        
        let audioBitrate = Bitrate(download: audioReceived, upload: audioSent)
        let videoBitrate = Bitrate(download: videoReceived, upload: videoSent)
        let mediaBitrate = MediaBitrate(audio: audioBitrate, video: videoBitrate)
        
        let packetLossData = PacketLossData(download: totalPacketLostWhileReceiving, upload: totalPacketLostWhileSending)
        
        let statsValue = StatsValue(bitrate: mediaBitrate, connectionQuality: quality, packetLoss: packetLossData)
        let message = JitsiStatsMessage(values: statsValue)

        return message
    }
}
