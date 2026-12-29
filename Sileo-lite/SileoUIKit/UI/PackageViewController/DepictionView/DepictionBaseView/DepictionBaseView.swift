//
//  DepictionBaseView.swift
//  Sileo
//
//  Created by CoolStar on 7/6/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//
//  Make sure to also update FeaturedBaseView.swift

import Foundation

// swiftlint:disable:next class_delegate_protocol
public protocol DepictionViewDelegate: NSObject {
    func subviewHeightChanged()
}

public protocol DepictionViewProtocol: DepictionViewDelegate {
    func depictionHeight(width: CGFloat) -> CGFloat
}

open class DepictionBaseView: UIView, DepictionViewProtocol {

    /// The upstream Sileo target used the `Sileo` module prefix. Sileo-lite
    /// builds the same views as `Sileo_lite`, so resolve the current module
    /// first and keep the old prefix as a fallback.
    static func resolveViewClass(_ className: String) -> DepictionBaseView.Type? {
        for module in ["Sileo_lite", "Sileo"] {
            if let cls = Bundle.main.classNamed("\(module).\(className)") as? DepictionBaseView.Type {
                return cls
            }
        }
        return Bundle.main.classNamed(className) as? DepictionBaseView.Type
    }
    
    internal weak var parentViewController: UIViewController?
    public weak var delegate: DepictionViewDelegate?
    internal var defaultTintColor: UIColor?
    private(set) var isActionable: Bool
    public var isHighlighted: Bool = false

    class func view(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor?, isActionable: Bool) -> DepictionBaseView? {
        guard var className = dictionary["class"] as? String else {
            return nil
        }
        
        if className == "DepictionMarkdownView" {
            if let rawFormat = dictionary["useRawFormat"] as? Bool,
                rawFormat == true {
                className = "DepictionMarkdownViewSlow"
            }
        }
        
        guard let rawclass = resolveViewClass(className) else {
            return nil
        }

        guard (rawclass as? FeaturedBaseView.Type) == nil else {
            return nil
        }

        let defaultTint = tintColor ?? UINavigationBar.appearance().tintColor ?? UIColor.tintColor
        var resolvedTint = defaultTint
        if let tintColorStr = dictionary["tintColor"] as? String,
           let parsedTint = UIColor(css: tintColorStr) {
            resolvedTint = parsedTint
        }

        return rawclass.init(dictionary: dictionary, viewController: viewController, tintColor: resolvedTint, isActionable: isActionable)
    }

    required public init?(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor, isActionable: Bool) {
        parentViewController = viewController

        self.defaultTintColor = tintColor
        self.isActionable = isActionable
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        self.tintColor = tintColor
    }

    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func subviewHeightChanged() {
        if let superDepictionView = self.superview as? DepictionViewDelegate {
            superDepictionView.subviewHeightChanged()
        }
        if let delegate = delegate {
            delegate.subviewHeightChanged()
        }
    }

    public func depictionHeight(width: CGFloat) -> CGFloat {
        0
    }
}
