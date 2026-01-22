//
//  ViewController.swift
//  WebRTC
//
//  Created by Stasel on 20/05/2018.
//  Copyright © 2018 Stasel. All rights reserved.
//

import UIKit

struct User: Comparable {
    static func < (lhs: User, rhs: User) -> Bool {
        lhs.id < rhs.id
    }
    
    let id: String = UUID().uuidString
    let name: String
    let email: String
    
    var callUser: CallUser {
        return CallUser.user(name: name, email: email, id: id)
    }
}

class MainViewController: UIViewController {

    private let room: String
    
    private let webRTCClient: CallManager
    private let user = User(name: "Igor Ferreira", email: "igor@futureworkshops.com")
    
    @IBOutlet private weak var muteButton: UIButton?
    @IBOutlet private weak var webRTCStatusLabel: UILabel?
    
    private var mute: Bool = false {
        didSet {
            let title = "Mute: \(self.mute ? "on" : "off")"
            self.muteButton?.setTitle(title, for: .normal)
        }
    }
    
    init(server: CallManager, room: String) {
        self.webRTCClient = server
        self.room = room
        super.init(nibName: String(describing: MainViewController.self), bundle: Bundle.main)
        self.webRTCClient.add(self)
    }
    
    deinit {
        self.webRTCClient.remove(self)
    }
    
    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "WebRTC Demo"
        self.webRTCStatusLabel?.text = "Connecting"
        self.webRTCClient.connect(completion: { _ in })
    }
    
    @IBAction private func dropCallTap(_ sender: UIButton) {
        self.webRTCClient.leaveConference()
    }
    
    @IBAction private func offerDidTap(_ sender: UIButton) {
        self.webRTCClient.create(room: self.room, user: self.user.callUser, videoEnabled: true, completion: { _ in })
    }
    
    @IBAction private func answerDidTap(_ sender: UIButton) {
        self.webRTCClient.join(room: self.room, user: self.user.callUser, videoEnabled: true, completion: { _ in })
    }
    
    @IBAction private func videoDidTap(_ sender: UIButton) {
        self.present(VideoViewController(webRTCClient: self.webRTCClient),
                     animated: true, completion: nil)
    }
    
    @IBAction private func muteDidTap(_ sender: UIButton) {
        self.webRTCClient.muted.toggle()
        let title = "Mute: \(self.webRTCClient.muted ? "on" : "off")"
        self.muteButton?.setTitle(title, for: .normal)
    }
}

extension CallManagerState: CustomStringConvertible {
    public var description: String {
        switch self {
        case .conference:
            return "In Conference"
        case .connecting:
            return "Connecting"
        case .connected:
            return "Connected"
        case .disconnected:
            return "Disconnected"
        case .joiningConference:
            return "Joining Conference"
        }
    }
}

extension MainViewController: CallManagerDelegate {
    func answerCall(with: CallUser, roomID: String, videoEnabled: Bool) {}
    func dropCall(with: CallUser, roomID: String) {}
    
    func stateChanged(on: CallManager, to: CallManagerState) {
        DispatchQueue.main.async { [weak self] in
            self?.webRTCStatusLabel?.text = to.description
        }
    }
    
    func serverHasUser(update: UserUpdate) {}
}

