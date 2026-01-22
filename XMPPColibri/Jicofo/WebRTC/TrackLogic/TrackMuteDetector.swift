//
//  TrackMuteDetector.swift
//  JitsiCall
//
//  Created by Igor Ferreira on 13/03/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation
import WebRTC

private let MUTE_DELAY: TimeInterval = 1.0

class TrackMuteDetector: NSObject {
    
    typealias MuteDetectorNotifier = (Bool) -> Void
    
    private var disposed: Bool = false
    private var frameCount: UInt = 0
    private var lastFrameCount: UInt = 0
    private var muted: Bool = false
    private var timer: Timer?
    private let rendererQueue: DispatchQueue
    private let notifier: MuteDetectorNotifier
    
    init(notifier: @escaping MuteDetectorNotifier) {
        self.notifier = notifier
        self.rendererQueue = DispatchQueue(label: "JitsiCall.WebRTC.TrackMuteDetector.\(UUID().uuidString)",
            qos: .utility)
        super.init()
    }
    
    func dispose() {
        guard !self.disposed else { return }
        
        self.rendererQueue.sync { [weak self] in
            self?.reset()
        }
    }
    
    func start() {
        self.rendererQueue.sync { [weak self] in
            self?.stopTimer()
            self?.configureTimer()
        }
    }
}

// MARK: - Private methods
extension TrackMuteDetector {
    private func configureTimer() {
        self.timer = Timer.scheduledTimer(withTimeInterval: MUTE_DELAY, repeats: true) { [weak self] _ in
            self?.rendererQueue.sync {
                self?.analyseFrames()
            }
        }
    }
    private func analyseFrames() {
        guard !self.disposed else { return }
        self.notifyMuted(muted: self.lastFrameCount == self.frameCount)
        self.lastFrameCount = self.frameCount
    }
    
    private func notifyMuted(muted: Bool) {
        guard muted != self.muted else { return }
        self.muted = muted
        self.notifier(muted)
    }
    
    private func reset() {
        self.disposed = true
        self.stopTimer()
    }
    private func stopTimer() {
        self.timer?.invalidate()
        self.timer = nil
    }
}

// MARK: - RTCVideoRenderer
extension TrackMuteDetector: RTCVideoRenderer {
    func setSize(_ size: CGSize) {
        // XXX unneeded for our purposes, but part of RTCVideoRenderer.
    }
    
    func renderFrame(_ frame: RTCVideoFrame?) {
        self.rendererQueue.sync { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.frameCount = strongSelf.frameCount + 1
        }
    }
}
