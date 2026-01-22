//
//  DDXMLElement+Jicofo.swift
//  XMPPColibri
//
//  Jicofo is one of the components that drives the Jitsi meet system (http://jitsi.org/).
//  This extension helps to consolidate helper methods to integrate with the custom XMPP
//  extensions of the system, as well as some behaviours of XEP-0166: Jingle.
//
//  Ref.: https://github.com/jitsi/jicofo
//
//  Created by Igor Ferreira on 05/03/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation
import XMPPFramework

extension DDXMLElement {

    /// Here, the code sarchs for elements that matches the description attributed,
    /// as specified by XEP-0167, that extends XEP-1066 to RTP sessions
    ///
    /// Ref.: https://xmpp.org/extensions/xep-0167.html#format
    func findDescription() -> DDXMLElement? {
        return self.element(forName: "description",
                            xmlnsPrefix: "urn:xmpp:jingle:apps:rtp:1")
    }
    
    func findContent(named content: String) -> DDXMLElement? {
        return self.elements(forName: "content")
            .first{ $0.attributeStringValue(forName: "name") == content }
    }
    
    func find(_ element: DDXMLElement, primaryKey: String? = nil) -> DDXMLElement? {
        guard let elementName = element.name else {
            return nil
        }
        
        if let key = primaryKey, let keyValue = element.attributeStringValue(forName: key) {
            return self.elements(forName: elementName)
            .first{ $0.attributeStringValue(forName: key) == keyValue }
        } else {
            return self.elements(forName: elementName)
                .first{ $0 == element }
        }
    }
}
