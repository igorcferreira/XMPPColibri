//
//  JitsiStat.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 25/03/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation

struct Bitrate: Codable {
    let download: Int
    let upload: Int
}

struct MediaBitrate: Codable {
    var download: Int { return audio.download + video.download }
    var upload: Int { return audio.upload + video.upload }
    let audio: Bitrate
    let video: Bitrate
}

struct PacketLossData: Codable {
    var total: Int { download + upload }
    let download: Int
    let upload: Int
}

struct StatsValue: Codable {
    let bitrate: MediaBitrate
    let connectionQuality: Int
    let packetLoss: PacketLossData
}

struct JitsiStatsMessage: Codable {
    let type: String
    let values: StatsValue
    
    init(type: String = "stats", values: StatsValue) {
        self.type = type
        self.values = values
    }
}
