//
//  NotificationConfig.swift
//  XMPPColibri
//
//  Created by Igor Ferreira on 23/12/2019.
//  Copyright © 2019 Future Workshops. All rights reserved.
//

import Foundation

struct NotificationConfig {
    let url: URL
    let access: String
    let secret: String
    
    init() {
        self.init(url: "https://notifiable.futureworkshops.com",
                  access: "d6sAM6WWcc5cG7CHciMf",
                  secret: "gn+EFv/Q8P0JC+bFZJOow7IcrLMr94LJxDFCu+Dxt2SqlZ4Of8mK+2qCLZtzxjwk8eyrrvgMm6tb1gEYN1hUIQ==")!
    }
    
    init?(url: String, access: String, secret: String) {
        guard let fullURL = URL(string: url) else {
            return nil
        }
        self.url = fullURL
        self.access = access
        self.secret = secret
    }
}
