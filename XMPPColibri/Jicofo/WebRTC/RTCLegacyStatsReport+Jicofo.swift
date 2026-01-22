//
//  RTCLegacyStatsReport.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 08/01/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation
import WebRTC

/**
 * Constructs a JSON <tt>String</tt> representation of a specific array of
 * <tt>RTCLegacyStatsReport</tt>s.
 * <p>
 * On iOS it is faster to (1) construct a single JSON <tt>String</tt>
 * representation of an array of <tt>RTCLegacyStatsReport</tt>s and (2) have it
 * pass through the data channel rather than the array of
 * <tt>RTCLegacyStatsReport</tt>s.
 *
 * @return an <tt>String</tt> which represents the specified <tt>stats</tt> in
 * JSON format
*/
extension Sequence where Element == RTCLegacyStatsReport {
    func toJSON() -> [String: String] {
        let reports: [String: String] = self
            .filter({ $0.type == "ssrc" })
            .map({ (report) in
                return report.valuesJSON()
            }).reduce([String: String](), { (result, item) -> [String: String] in
                //We are giving preferences to the first occurance
                //of specific value. This is a simple conflict resolution.
                return result.merging(item, uniquingKeysWith: { originalValue, _ in return originalValue })
            })
        return reports
    }
}

private extension RTCLegacyStatsReport {
    func valuesJSON() -> [String: String] {
        return self.values.reduce([String: String]()) { (result, item) in
            let (key, value) = item
            var iteration = result
            iteration[key] = value
            return iteration
        }
    }
}
