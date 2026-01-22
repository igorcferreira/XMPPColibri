//
//  Logger.swift
//  JitsiCall
//
//  Created by Igor Ferreira on 25/02/2020.
//  Copyright © 2020 Future Workshops. All rights reserved.
//

import Foundation

struct Logger {
    func logAndFail(_ message: String, file: String = #file, line: Int = #line) {
        self.log(message, file: file, line: line)
        assertionFailure(message)
    }
    
    func log(_ message: String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let url = URL(fileURLWithPath: file)
        let filename: String = url.lastPathComponent
        print("\(filename)#\(line): \(message)")
        #endif
    }
}
