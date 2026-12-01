//
//  Item.swift
//  BigNote
//
//  Created by Gp. on 12/1/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
