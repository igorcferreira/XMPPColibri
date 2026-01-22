//
//  XMPPColibriJingleTests.swift
//  XMPPColibriTests
//
//  Created by Igor Ferreira on 15/04/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import XCTest
@testable import XMPPColibri
@testable import XMPPFramework

class XMPPColibriJingleTests: XCTestCase {
    /// SDP is not loaded from file because of mandatory \r\n in the string (that could be broken on file)
    var sdp: String {
        "v=0\r\no=- 6421101821748742807 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\na=group:BUNDLE audio video\r\na=msid-semantic: WMS 4453384461419433454\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111 103 104 9 102 0 8 106 105 13 110 112 113 126\r\nc=IN IP4 0.0.0.0\r\na=rtcp:9 IN IP4 0.0.0.0\r\na=ice-ufrag:SIIm\r\na=ice-pwd:Z9jDGSNSZ2d5Stv0Cm+55Ezt\r\na=ice-options:trickle renomination\r\na=fingerprint:sha-256 26:1C:0E:4B:66:BD:71:3D:14:D8:8B:8E:91:43:EB:4A:E9:2E:2C:51:A2:62:6F:72:C8:74:2B:C9:CB:B3:D8:CC\r\na=setup:actpass\r\na=mid:audio\r\na=extmap:1 urn:ietf:params:rtp-hdrext:ssrc-audio-level\r\na=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time\r\na=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01\r\na=sendrecv\r\na=rtcp-mux\r\na=rtpmap:111 opus/48000/2\r\na=rtcp-fb:111 transport-cc\r\na=fmtp:111 minptime=10;useinbandfec=1\r\na=rtpmap:103 ISAC/16000\r\na=rtpmap:104 ISAC/32000\r\na=rtpmap:9 G722/8000\r\na=rtpmap:102 ILBC/8000\r\na=rtpmap:0 PCMU/8000\r\na=rtpmap:8 PCMA/8000\r\na=rtpmap:106 CN/32000\r\na=rtpmap:105 CN/16000\r\na=rtpmap:13 CN/8000\r\na=rtpmap:110 telephone-event/48000\r\na=rtpmap:112 telephone-event/32000\r\na=rtpmap:113 telephone-event/16000\r\na=rtpmap:126 telephone-event/8000\r\na=ssrc:2809049263 cname:1UQMZ7Oa0fnrqY4y\r\na=ssrc:2809049263 msid:4453384461419433454 4453384461419433454a0\r\na=ssrc:2809049263 mslabel:4453384461419433454\r\na=ssrc:2809049263 label:4453384461419433454a0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 100 101 127 124 125\r\nc=IN IP4 0.0.0.0\r\na=rtcp:9 IN IP4 0.0.0.0\r\na=ice-ufrag:SIIm\r\na=ice-pwd:Z9jDGSNSZ2d5Stv0Cm+55Ezt\r\na=ice-options:trickle renomination\r\na=fingerprint:sha-256 26:1C:0E:4B:66:BD:71:3D:14:D8:8B:8E:91:43:EB:4A:E9:2E:2C:51:A2:62:6F:72:C8:74:2B:C9:CB:B3:D8:CC\r\na=setup:actpass\r\na=mid:video\r\na=extmap:14 urn:ietf:params:rtp-hdrext:toffset\r\na=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time\r\na=extmap:13 urn:3gpp:video-orientation\r\na=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01\r\na=extmap:5 http://www.webrtc.org/experiments/rtp-hdrext/playout-delay\r\na=extmap:6 http://www.webrtc.org/experiments/rtp-hdrext/video-content-type\r\na=extmap:7 http://www.webrtc.org/experiments/rtp-hdrext/video-timing\r\na=extmap:8 http://tools.ietf.org/html/draft-ietf-avtext-framemarking-07\r\na=extmap:9 http://www.webrtc.org/experiments/rtp-hdrext/color-space\r\na=sendrecv\r\na=rtcp-mux\r\na=rtcp-rsize\r\na=rtpmap:96 VP8/90000\r\na=rtcp-fb:96 goog-remb\r\na=rtcp-fb:96 transport-cc\r\na=rtcp-fb:96 ccm fir\r\na=rtcp-fb:96 nack\r\na=rtcp-fb:96 nack pli\r\na=rtpmap:97 rtx/90000\r\na=fmtp:97 apt=96\r\na=rtpmap:98 VP9/90000\r\na=rtcp-fb:98 goog-remb\r\na=rtcp-fb:98 transport-cc\r\na=rtcp-fb:98 ccm fir\r\na=rtcp-fb:98 nack\r\na=rtcp-fb:98 nack pli\r\na=rtpmap:99 rtx/90000\r\na=fmtp:99 apt=98\r\na=rtpmap:100 H264/90000\r\na=rtcp-fb:100 goog-remb\r\na=rtcp-fb:100 transport-cc\r\na=rtcp-fb:100 ccm fir\r\na=rtcp-fb:100 nack\r\na=rtcp-fb:100 nack pli\r\na=fmtp:100 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f\r\na=rtpmap:101 rtx/90000\r\na=fmtp:101 apt=100\r\na=rtpmap:127 red/90000\r\na=rtpmap:124 rtx/90000\r\na=fmtp:124 apt=127\r\na=rtpmap:125 ulpfec/90000\r\na=ssrc-group:FID 2962329147 2351177974\r\na=ssrc:2962329147 cname:1UQMZ7Oa0fnrqY4y\r\na=ssrc:2962329147 msid:4453384461419433454 4453384461419433454v0\r\na=ssrc:2962329147 mslabel:4453384461419433454\r\na=ssrc:2962329147 label:4453384461419433454v0\r\na=ssrc:2351177974 cname:1UQMZ7Oa0fnrqY4y\r\na=ssrc:2351177974 msid:4453384461419433454 4453384461419433454v0\r\na=ssrc:2351177974 mslabel:4453384461419433454\r\na=ssrc:2351177974 label:4453384461419433454v0\r\n"
    }
    
    /// This is a variable to encapsulate the load of data from Bundle
    var jingleString: String? {
        let bundle = Bundle(for: XMPPColibriJingleTests.self)
        guard let path = bundle.path(forResource: "jingle_accept", ofType: "xml") else {
            return nil
        }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return nil
        }
        guard let content = String(data: data, encoding: .utf8) else {
            return nil
        }
        return content
    }
    
    /// This is a variable to encapsulate the load of data from Bundle
    var candidateString: String? {
        let bundle = Bundle(for: XMPPColibriJingleTests.self)
        guard let path = bundle.path(forResource: "jingle_candidate", ofType: "xml") else {
            return nil
        }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return nil
        }
        guard let content = String(data: data, encoding: .utf8) else {
            return nil
        }
        return content
    }
    
    func testSDPParse() {
        let initiator = XMPPJID(user: "room", domain: "muc.jid.com", resource: "initiator")!
        let peerJID = XMPPJID(user: "room", domain: "muc.jid.com", resource: "receiver")!
        let sessionID = UUID().uuidString
        let parser = XMPPJingleSDPUtil()
        let sdp = self.sdp
        guard let iq = parser.sdp(toXMPP: sdp, action: "session-initiate", initiator: initiator, target: peerJID, uid: UUID().uuidString, sid: sessionID) else {
            XCTFail("Invalid IQ")
            return
        }
        iq.addAttribute(withName: "from", stringValue: initiator.full)
        guard let _ = iq.elements(forName: "jingle").first else {
            XCTFail("Invalid IQ")
            return
        }
        
        print(iq)
    }
    
    func testCandidateParse() {
        guard let jingleString = self.candidateString else {
            XCTFail("Unable to load Jingle")
            return
        }
        
        guard let iq: XMPPIQ = try? XMPPIQ(xmlString: jingleString) else {
            XCTFail("Unable to create Jingle IQ")
            return
        }
        
        let parser = XMPPJingleSDPUtil()
        guard let data = parser.xmpp(toCandidate: iq) else {
            XCTFail("Failed to parse candidate data")
            return
        }
        
        XCTAssertNotNil(data["candidate"] as? String, "Unable to create a candidate")
        XCTAssertNotNil(data["id"] as? String, "Candidate without a media id")
        
        XCTAssertEqual(data["candidate"] as? String, "a=candidate:3362660723 1 UDP 2122260223 192.168.232.2 60516 typ host generation 0 network-id 5", "Invalid candidate parsing")
        
        let index = (data["index"] as? Int) ?? 0
        XCTAssertEqual(index, 0, "Index is not as expected")
        
        print("Candidate at \(index): \(data)")
    }
    
    func testJingleParse() {
        
        guard let jingleString = self.jingleString else {
            XCTFail("Unable to load Jingle")
            return
        }
        
        guard let iq: XMPPIQ = try? XMPPIQ(xmlString: jingleString) else {
            XCTFail("Unable to create Jingle IQ")
            return
        }
        
        let parser = XMPPJingleSDPUtil()
        guard let sdpString = parser.xmpp(toSDP: iq) else {
            XCTFail("Invalid Jingle. Couldn't be converted into sdpString")
            return
        }

        let elements = sdpString.components(separatedBy: "\r\n")
        XCTAssertEqual(elements.last, "", "SDP String do not contain terminator empty string")
        XCTAssertGreaterThan(elements.count, 5, "SDP String contains only the header")
        XCTAssertNotNil(elements.first(where: { $0.contains("m=video") }), "SDP string does not contain video media")
        XCTAssertNotNil(elements.first(where: { $0.contains("m=audio") }), "SDP string does not contain video media")
        XCTAssertNotNil(elements.first(where: { $0.contains("a=rtcp-mux") }), "SDP string does not contain mux instruction")
        XCTAssertNotNil(elements.first(where: { $0.contains("a=ssrc:") }), "SDP string without a source")
        
        elements.filter({ $0.contains(" msid:") })
            .forEach({ self.check(msidLine: $0) })
        
        let medias = self.extractMedias(sdp: sdpString)
        medias.forEach({ media in
            XCTAssertTrue(elements.contains(where: { $0.hasPrefix("m=\(media)") }), "SDP do not have media \(media)")
        })
    }
    
    /// Looks for the group attribute, where it should be present the label for all medias
    /// - Parameter sdpString: Full SDP string, where the group attribute should be found
    /// - Returns: The media names as stated in the group attribute
    private func extractMedias(sdp sdpString: String) -> [String] {
        let elements = sdpString.components(separatedBy: "\r\n")
        let groups = elements.filter({ $0.hasPrefix("a=group:") })
        XCTAssertEqual(groups.count, 1, "Invalid number of groups")
        guard let groupLine = elements.first else {
            return []
        }
        var groupElements = groupLine.components(separatedBy: " ")
        groupElements.remove(at: 0)
        return groupElements
    }
    
    /// This looks to a string checking some expected configurations for a MSID attribute
    /// - Parameter msidLine: SDP line that is supposed to be the MSID line
    private func check(msidLine: String) {
        XCTAssertTrue(msidLine.contains("a=ssrc:"), "Non-source line")
        XCTAssertTrue(msidLine.contains(" msid:"), "Non-msid line")
        let components = msidLine.components(separatedBy: " ")
        XCTAssertEqual(components.count, 3, "Wrong number of elements in line")
    }
}
