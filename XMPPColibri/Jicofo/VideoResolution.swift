//
//  VideoResolution.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 05/03/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation
import UIKit

public struct VideoResolution {
    let maxSize: CGSize
    let streamFPS: UInt
    
    public init(width: UInt = 1024, height: UInt = 768, fps: UInt = 30) {
        self.maxSize = CGSize(width: CGFloat(width), height: CGFloat(height))
        self.streamFPS = fps
    }
}

