//
//  SileoTheme.swift
//  Sileo
//
//  Created by Skitty on 8/2/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import UIKit
import Evander

@objc enum SileoThemeInterfaceStyle: Int, Codable {
    case dark = 0
    case light
    case system
}

enum SileoThemeIdentifier {
    static let light = "sileo.light"
    static let dark = "sileo.dark"
    static let adaptive = "sileo.adaptive"
    static let system = "sileo.system"

    /// Display names used by earlier builds, including both bundled localizations.
    /// They are still accepted so an existing theme selection survives an update.
    static let legacyNames: [String: String] = [
        "Sileo Light": light,
        "Sileo-lite Light": light,
        "Светлый Sileo-lite": light,
        "Sileo Dark": dark,
        "Sileo-lite Dark": dark,
        "Темный Sileo-lite": dark,
        "Sileo Adaptive": adaptive,
        "Sileo-lite Adaptive": adaptive,
        "Адаптивный Sileo-lite": adaptive,
        "System": system,
        "Система": system
    ]
}

class SileoTheme: NSObject {
    var name: String
    var identifier: String?
    @objc var preferredUserInterfaceStyle = SileoThemeInterfaceStyle.system
    
    var backgroundColor: UIColor?
    var secondaryBackgroundColor: UIColor?
    var labelColor: UIColor?
    var highlightColor: UIColor?
    var seperatorColor: UIColor?
    var headerColor: UIColor?
    var bannerColor: UIColor?
    
    var codable: SileoCodableTheme {
        SileoCodableTheme(name: name, preferredUserInterfaceStyle: preferredUserInterfaceStyle, backgroundColor: .init(backgroundColor), secondaryBackgroundColor: .init(secondaryBackgroundColor), labelColor: .init(labelColor), highlightColor: .init(highlightColor), seperatorColor: .init(seperatorColor), headerColor: .init(headerColor), bannerColor: .init(bannerColor))
    }
    
    init(name: String, interfaceStyle: SileoThemeInterfaceStyle, identifier: String? = nil) {
        self.name = name
        self.identifier = identifier
        preferredUserInterfaceStyle = interfaceStyle
    }
}

// The following 2 structs, CodableColor and SileoCodableTheme,
// Exist for the purpose of being able to encode and save a theme.
// CodableColor interops with UIColor
// and SileoCodableTheme interops with the non-Codable SileoTheme class


struct CodableColor: Codable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    let alpha: CGFloat
    
    var uiColor: UIColor {
        .init(red: self.red, green: self.green, blue: self.blue, alpha: self.alpha)
    }
    
    init?(_ color: UIColor?) {
        guard let color = color,
        let rgba = color.rgba else {
            return nil
        }

        self.red = rgba.red
        self.green = rgba.green
        self.blue = rgba.blue
        self.alpha = rgba.alpha
    }
}


struct SileoCodableTheme: Codable {
    let name: String
    var preferredUserInterfaceStyle: SileoThemeInterfaceStyle = .system
    
    var backgroundColor: CodableColor?
    var secondaryBackgroundColor: CodableColor?
    var labelColor: CodableColor?
    var highlightColor: CodableColor?
    var seperatorColor: CodableColor?
    var headerColor: CodableColor?
    var bannerColor: CodableColor?
    
    var sileoTheme: SileoTheme {
        let theme = SileoTheme(name: name, interfaceStyle: preferredUserInterfaceStyle)
        theme.backgroundColor = backgroundColor?.uiColor
        theme.secondaryBackgroundColor = secondaryBackgroundColor?.uiColor
        theme.labelColor = labelColor?.uiColor
        theme.highlightColor = highlightColor?.uiColor
        theme.seperatorColor = seperatorColor?.uiColor
        theme.headerColor = headerColor?.uiColor
        theme.bannerColor = bannerColor?.uiColor
        return theme
    }
}
