//
//  FeaturedHeaderView.swift
//  Sileo
//
//  Created by CoolStar on 7/6/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

class FeaturedHeaderView: FeaturedBaseView {
    var headerLabel: UILabel?
    var subtitleLabel: UILabel?
    let useMargins: Bool
    let useBottomMargin: Bool
    
    required init?(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor, isActionable: Bool) {
        guard let title = dictionary["title"] as? String else {
            return nil
        }
        useMargins = (dictionary["useMargins"] as? Bool) ?? true
        useBottomMargin = (dictionary["useBottomMargin"] as? Bool) ?? true
        
        headerLabel = UILabel(frame: .zero)
        super.init(dictionary: dictionary, viewController: viewController, tintColor: tintColor, isActionable: isActionable)
        
        let useBoldText = (dictionary["useBoldText"] as? Bool) ?? true
        if useBoldText {
            headerLabel?.textColor = .sileoLabel
            headerLabel?.font = UIFont.systemFont(ofSize: 22, weight: .bold)
            
            weak var weakSelf = self
            NotificationCenter.default.addObserver(weakSelf as Any,
                                                   selector: #selector(updateSileoColors),
                                                   name: SileoThemeManager.sileoChangedThemeNotification,
                                                   object: nil)
        } else {
            headerLabel?.textColor = UIColor(white: 175.0/255.0, alpha: 1)
            headerLabel?.font = UIFont.systemFont(ofSize: 22)
        }
        headerLabel?.text = title
        
        if let subtitle = dictionary["subtitle"] as? String, !subtitle.isEmpty {
            let label = UILabel(frame: .zero)
            label.text = subtitle
            label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
            label.textColor = .sileoLabel
            label.alpha = 0.6
            label.numberOfLines = 0
            addSubview(label)
            subtitleLabel = label
        }
        
        let alignment = (dictionary["alignment"] as? Int) ?? 0
        switch alignment {
        case 1: do {
            headerLabel?.textAlignment = .center
            break
            }
        case 2: do {
            headerLabel?.textAlignment = .right
            break
            }
        default: do {
            headerLabel?.textAlignment = .left
            break
            }
        }
        
        addSubview(headerLabel!)
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    @objc func updateSileoColors() {
        headerLabel?.textColor = .sileoLabel
        subtitleLabel?.textColor = .sileoLabel
    }
    
    override func depictionHeight(width: CGFloat) -> CGFloat {
        let extra: CGFloat = subtitleLabel == nil ? 0 : 20
        guard useMargins else {
            return 26 + extra
        }
        guard useBottomMargin else {
            return 34 + extra
        }
        return 42 + extra
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        if useMargins {
            headerLabel?.frame = CGRect(x: 16, y: 8, width: self.bounds.width - 32, height: 26)
            subtitleLabel?.frame = CGRect(x: 16, y: 34, width: self.bounds.width - 32, height: 18)
        } else {
            headerLabel?.frame = CGRect(origin: .zero, size: CGSize(width: self.bounds.width, height: 26))
            subtitleLabel?.frame = CGRect(x: 0, y: 26, width: self.bounds.width, height: 18)
        }
    }
}
