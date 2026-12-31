//
//  SileoThemeManager.swift
//  Sileo
//
//  Created by Skitty on 8/2/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Evander
import ZippyJSON

func dynamicColor(default defaultColor: UIColor, dark: UIColor) -> UIColor {
    if #available(iOS 13.0, *) {
        return UIColor(dynamicProvider: { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return dark
            } else {
                return defaultColor
            }
        })
    }
    return defaultColor
}

class SileoThemeManager: NSObject {
    @objc static var shared = SileoThemeManager()
    static let sileoChangedThemeNotification = Notification.Name("sileoChangedThemeNotification")
    static let currentThemeKey = "currentTheme"

    private let defaults: UserDefaults
    var tintColor: UIColor

    @objc var currentTheme: SileoTheme
    var themeList = [SileoTheme]()

    override convenience init() {
        self.init(defaults: .standard)
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults

        let lightTheme = SileoTheme(name: String(localizationKey: "Sileo_Light"), interfaceStyle: .light, identifier: SileoThemeIdentifier.light)
        lightTheme.backgroundColor = .white
        lightTheme.secondaryBackgroundColor = UIColor(white: 245/255, alpha: 1)
        lightTheme.labelColor = .black
        lightTheme.highlightColor = UIColor(white: 0.9, alpha: 1)
        lightTheme.seperatorColor = UIColor(red: 234.0/255.0, green: 234.0/255.0, blue: 236.0/255.0, alpha: 1)
        lightTheme.headerColor = UIColor(red: 0.898, green: 0.98, blue: 1, alpha: 0.5)
        lightTheme.bannerColor = UIColor(red: 0.941, green: 0.996, blue: 1, alpha: 1)
        themeList.append(lightTheme)

        let darkTheme = SileoTheme(name: String(localizationKey: "Sileo_Dark"), interfaceStyle: .dark, identifier: SileoThemeIdentifier.dark)
        darkTheme.backgroundColor = UIColor(red: 28/255, green: 28/255, blue: 30/255, alpha: 1)
        darkTheme.secondaryBackgroundColor = UIColor(white: 60/255, alpha: 1)
        darkTheme.labelColor = .white
        darkTheme.highlightColor = UIColor(white: 0.2, alpha: 1)
        darkTheme.seperatorColor = UIColor(red: 71.0/255.0, green: 71.0/255.0, blue: 73.0/255.0, alpha: 1)
        darkTheme.headerColor = UIColor(red: 0.02, green: 0.1, blue: 0.2, alpha: 0.5)
        darkTheme.bannerColor = UIColor(red: 0.059, green: 0.004, blue: 0, alpha: 1)
        themeList.append(darkTheme)
        
        if #available(iOS 13.0, *) {
            let adaptiveTheme = SileoTheme(name: String(localizationKey: "Sileo_Adaptive"), interfaceStyle: .system, identifier: SileoThemeIdentifier.adaptive)
            adaptiveTheme.backgroundColor = dynamicColor(default: .white,
                                                         dark: UIColor(red: 28/255, green: 28/255, blue: 30/255, alpha: 1))
            adaptiveTheme.secondaryBackgroundColor = dynamicColor(default: UIColor(white: 245/255, alpha: 1),
                                                                  dark: UIColor(white: 60/255, alpha: 1))
            adaptiveTheme.labelColor = .label
            adaptiveTheme.highlightColor = dynamicColor(default: UIColor(white: 0.9, alpha: 1),
                                                        dark: UIColor(white: 0.2, alpha: 1))
            adaptiveTheme.seperatorColor = .separator
            adaptiveTheme.headerColor = dynamicColor(default: UIColor(red: 0.898, green: 0.98, blue: 1, alpha: 0.5),
                                                     dark: UIColor(red: 0.02, green: 0.1, blue: 0.2, alpha: 0.5))
            adaptiveTheme.bannerColor = dynamicColor(default: UIColor(red: 0.941, green: 0.996, blue: 1, alpha: 1),
                                                     dark: UIColor(red: 0.059, green: 0.004, blue: 0, alpha: 1))
            themeList.append(adaptiveTheme)
            
            let systemTheme = SileoTheme(name: String(localizationKey: "System"), interfaceStyle: .system, identifier: SileoThemeIdentifier.system)
            systemTheme.backgroundColor = .systemBackground
            systemTheme.secondaryBackgroundColor = .secondarySystemBackground
            systemTheme.labelColor = .label
            systemTheme.highlightColor = .tertiarySystemBackground
            systemTheme.seperatorColor = .separator
            systemTheme.headerColor = .tertiarySystemBackground
            systemTheme.bannerColor = .secondarySystemBackground
            themeList.append(systemTheme)
        }
        
        var defaultTheme = lightTheme
        if #available(iOS 13.0, *), let systemTheme = themeList.first(where: { $0.identifier == SileoThemeIdentifier.system }) {
            defaultTheme = systemTheme
        }

        let fallbackColor = UIColor(red: 44/255, green: 177/255, blue: 190/255, alpha: 1)
        if let archivedData = defaults.value(forKey: "tintColor") as? Data {
            let unarchivedData = try? NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(archivedData) as? UIColor
            self.tintColor = unarchivedData ?? fallbackColor
        } else {
            self.tintColor = fallbackColor
        }

        if let userSavedThemesData = defaults.data(forKey: "userSavedThemes"),
           let userSavedThemes = try? ZippyJSONDecoder().decode([SileoCodableTheme].self, from: userSavedThemesData) {
            for theme in userSavedThemes.map({ $0.sileoTheme }) where !themeList.contains(where: { $0.name == theme.name }) {
                themeList.append(theme)
            }
        }

        currentTheme = defaultTheme
        super.init()

        let storedTheme = defaults.string(forKey: Self.currentThemeKey)
        currentTheme = resolveTheme(storedValue: storedTheme, defaultTheme: defaultTheme)
        // Migrate legacy localized display names to stable built-in identifiers.
        if let storedTheme, storedTheme != persistenceValue(for: currentTheme) {
            defaults.set(persistenceValue(for: currentTheme), forKey: Self.currentThemeKey)
        }
    }

    private func resolveTheme(storedValue: String?, defaultTheme: SileoTheme) -> SileoTheme {
        guard let storedValue, !storedValue.isEmpty else { return defaultTheme }
        if let builtIn = themeList.first(where: { $0.identifier == storedValue }) {
            return builtIn
        }
        if let named = themeList.first(where: { $0.name == storedValue }) {
            return named
        }
        if let identifier = SileoThemeIdentifier.legacyNames[storedValue],
           let legacy = themeList.first(where: { $0.identifier == identifier }) {
            return legacy
        }
        return defaultTheme
    }

    private func persistenceValue(for theme: SileoTheme) -> String {
        theme.identifier ?? theme.name
    }

    func activate(theme: SileoTheme) {
        currentTheme = theme
        defaults.set(persistenceValue(for: theme), forKey: Self.currentThemeKey)
        FRUIView.animate(withDuration: 0.25) {
            NotificationCenter.default.post(name: SileoThemeManager.sileoChangedThemeNotification, object: nil)
        }
        updateUserInterface()
    }
    
    func resetTintColor() {
        setTintColor(UIColor(red: 44/255, green: 177/255, blue: 190/255, alpha: 1))
    }
    
    func setTintColor(_ color: UIColor) {
        tintColor = color
        
        if let archivedData = try? NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: false) {
            defaults.set(archivedData, forKey: "tintColor")
        }
        
        FRUIView.animate(withDuration: 0.25) {
            NotificationCenter.default.post(name: SileoThemeManager.sileoChangedThemeNotification, object: nil)
        }
        updateUserInterface()
    }
    
    func updateUserInterface() {
        if #available(iOS 13.0, *) {
            for window in UIApplication.shared.windows {
                if currentTheme.preferredUserInterfaceStyle == .light {
                    window.overrideUserInterfaceStyle = .light
                } else if currentTheme.preferredUserInterfaceStyle == .dark {
                    window.overrideUserInterfaceStyle = .dark
                } else {
                    window.overrideUserInterfaceStyle = .unspecified
                }
            }
        }
        if let barButton = NSClassFromString("UICalloutBarButton") as? UIButton.Type {
            let button = barButton.appearance()
            button.setTitleColor(UIColor.isDarkModeEnabled ? .black : .white, for: .normal)
            button.backgroundColor = UIColor.isDarkModeEnabled ? UIColor(red: 0.85, green: 0.85, blue: 0.85, alpha: 1.00) : UIColor(red: 0.20, green: 0.20, blue: 0.20, alpha: 1.00)
        }
        // The accent picked in Settings must reach standard UIKit controls
        // too, not only Sileo's custom views. Existing windows inherit this
        // value; the appearance entries cover controllers created later.
        for window in UIApplication.shared.windows {
            window.tintColor = tintColor
        }
        UINavigationBar.appearance().tintColor = tintColor
        UIToolbar.appearance().tintColor = tintColor
        UITabBar.appearance().tintColor = tintColor
    }
}

/// Round accent "+" used by primary navigation actions. It listens for the
/// tint notification so an already visible button changes immediately after
/// the user picks another "Tint Color" in Settings.
final class SileoCircularAddButton: UIButton {
    convenience init(accessibilityLabel: String) {
        self.init(frame: .zero)
        self.accessibilityLabel = accessibilityLabel
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 30),
            heightAnchor.constraint(equalToConstant: 30)
        ])
        layer.cornerRadius = 15
        layer.masksToBounds = true
        layer.cornerCurve = .continuous
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(applyAccent),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        applyAccent()
    }

    @objc private func applyAccent() {
        let accent = SileoThemeManager.shared.tintColor
        backgroundColor = accent
        tintColor = Self.foregroundColor(on: accent)
        setImage(UIImage(systemName: "plus",
                         withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)),
                 for: .normal)
    }

    /// Keep the plus readable when the chosen accent is very light.
    private static func foregroundColor(on color: UIColor) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return .white }
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance > 0.55 ? .black : .white
    }
}
