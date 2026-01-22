/*
    Copyright (C) 2016 Apple Inc. All Rights Reserved.
    See LICENSE.txt for this sample’s licensing information
    
    Abstract:
    Extension to allow creating a CallKit CXStartCallAction from an NSUserActivity which the app was launched with
*/

import Foundation
import Intents

extension NSUserActivity {
    var callIntent: SupportedStartCallIntent? {
        return self.interaction?.intent as? SupportedStartCallIntent
    }
    
    var startCallHandle: CallUser? {
        return self.callIntent?.user
    }

    var video: Bool {
        return self.callIntent?.supportsVideo ?? false
    }
}

protocol SupportedStartCallIntent {
    var contacts: [INPerson]? { get }
    var supportsVideo: Bool { get }
    var user: CallUser? { get }
}

extension SupportedStartCallIntent where Self: INIntent {
    var user: CallUser? {
        //TODO: Implement the extraction of CallUser information from Intent.
        //This is needed to add support of starting a call from the Contact app.
        //For now, it is disabled because the app needs to check if can perform such call,
        //and, for that, we need to create a support plan first.
        return nil
    }
}

@available(iOS 13.0, *)
extension INStartCallIntent: SupportedStartCallIntent {
    var supportsVideo: Bool {
        switch self.callCapability {
        case .videoCall: return true
        case .audioCall, .unknown: return false
        @unknown default: return false
        }
    }
}

@available(iOS, introduced: 10.0, deprecated: 13.0, message: "Extension is here to support old type")
extension INStartAudioCallIntent: SupportedStartCallIntent {
    var supportsVideo: Bool {
        return false
    }
}
@available(iOS, introduced: 10.0, deprecated: 13.0, message: "Extension is here to support old type")
extension INStartVideoCallIntent: SupportedStartCallIntent {
    var supportsVideo: Bool {
        return true
    }
}
