//
//  FeaturedBaseView.swift
//  Sileo
//
//  Created by CoolStar on 7/6/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//
//  Make sure to also update DepictionBaseView.swift

import UIKit

protocol FeaturedViewDelegate: DepictionViewDelegate {
}

open class FeaturedBaseView: DepictionBaseView {
    @objc override class func view(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor?, isActionable: Bool) -> DepictionBaseView? {
        guard let className = dictionary["class"] as? String else {
            return nil
        }
        
        guard let rawclass = DepictionBaseView.resolveViewClass(className) else {
            return nil
        }
        
        // `UINavigationBar.appearance().tintColor` can be nil before the
        // original Sileo theme is fully applied; force-unwrapping that
        // implicitly-unwrapped value crashed the Featured feed at launch.
        let defaultTint = tintColor ?? UINavigationBar.appearance().tintColor ?? UIColor.tintColor
        var resolvedTint = defaultTint
        if let tintColorStr = dictionary["tintColor"] as? String,
           let parsedTint = UIColor(css: tintColorStr) {
            resolvedTint = parsedTint
        }
        
        return rawclass.init(dictionary: dictionary, viewController: viewController, tintColor: resolvedTint, isActionable: isActionable)
    }
    
    required public init?(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor, isActionable: Bool) {
        super.init(dictionary: dictionary, viewController: viewController, tintColor: tintColor, isActionable: isActionable)
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Generic announcement/repository cards for the Sileo-lite featured feed.
/// Feed JSON can contain any number of `items`; each item is title + body and
/// an optional action (`openSources`, `openPackages`, or an HTTP(S) URL).
final class FeaturedAnnouncementsView: FeaturedBaseView {
    private struct Card {
        let title: String
        let body: String
        let action: String
        let cardView: UIView
        let titleLabel: UILabel
        let bodyLabel: UILabel
        let button: UIButton?
    }

    private var cards: [Card] = []
    private let horizontalInset: CGFloat = 16
    private let cardSpacing: CGFloat = 12
    private let verticalInset: CGFloat = 8
    private let cardPadding: CGFloat = 14
    private let buttonHeight: CGFloat = 34
    private let titleFont = UIFont.systemFont(ofSize: 17, weight: .semibold)
    private let bodyFont = UIFont.systemFont(ofSize: 14, weight: .regular)

    required init?(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor, isActionable: Bool) {
        guard let items = dictionary["items"] as? [[String: Any]], !items.isEmpty else { return nil }
        super.init(dictionary: dictionary, viewController: viewController, tintColor: tintColor, isActionable: isActionable)

        for (index, item) in items.enumerated() {
            guard let title = item["title"] as? String,
                  !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let body = (item["body"] as? String) ?? ""
            let action = (item["buttonAction"] as? String) ?? (item["action"] as? String) ?? ""
            let buttonTitle = (item["buttonTitle"] as? String) ?? "Open"

            let cardView = UIView()
            cardView.backgroundColor = .sileoContentBackgroundColor
            cardView.layer.cornerRadius = 14
            cardView.layer.cornerCurve = .continuous
            cardView.clipsToBounds = true

            let titleLabel = UILabel()
            titleLabel.font = titleFont
            titleLabel.textColor = .sileoLabel
            titleLabel.numberOfLines = 0
            titleLabel.text = title
            cardView.addSubview(titleLabel)

            let bodyLabel = UILabel()
            bodyLabel.font = bodyFont
            bodyLabel.textColor = .sileoLabel.withAlphaComponent(0.72)
            bodyLabel.numberOfLines = 0
            bodyLabel.text = body
            if !body.isEmpty { cardView.addSubview(bodyLabel) }

            var button: UIButton?
            if !action.isEmpty {
                let actionButton = UIButton(type: .system)
                var config = UIButton.Configuration.filled()
                config.title = buttonTitle
                config.cornerStyle = .capsule
                config.baseBackgroundColor = .tintColor
                config.baseForegroundColor = .white
                config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
                config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                    var outgoing = incoming
                    outgoing.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
                    return outgoing
                }
                actionButton.configuration = config
                actionButton.tag = cards.count
                actionButton.accessibilityIdentifier = "featured-card-action-\(index)"
                actionButton.addTarget(self, action: #selector(actionTapped(_:)), for: .touchUpInside)
                cardView.addSubview(actionButton)
                button = actionButton
            }
            cards.append(Card(title: title, body: body, action: action, cardView: cardView,
                              titleLabel: titleLabel, bodyLabel: bodyLabel, button: button))
        }
        guard !cards.isEmpty else { return nil }
        cards.forEach { addSubview($0.cardView) }
    }

    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func textHeight(_ text: String, font: UIFont, width: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let rect = (text as NSString).boundingRect(with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
                                                   options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                   attributes: [.font: font], context: nil)
        return ceil(rect.height)
    }

    private func cardHeight(_ card: Card, cardWidth: CGFloat) -> CGFloat {
        let contentWidth = max(1, cardWidth - (2 * cardPadding))
        var height = cardPadding + textHeight(card.title, font: titleFont, width: contentWidth)
        if !card.body.isEmpty {
            height += 6 + textHeight(card.body, font: bodyFont, width: contentWidth)
        }
        if card.button != nil { height += 12 + buttonHeight }
        return height + cardPadding
    }

    override func depictionHeight(width: CGFloat) -> CGFloat {
        let cardWidth = max(1, width - (2 * horizontalInset))
        let heights = cards.map { cardHeight($0, cardWidth: cardWidth) }
        return heights.reduce(0, +) + cardSpacing * CGFloat(max(0, cards.count - 1)) + (2 * verticalInset)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let cardWidth = max(1, bounds.width - (2 * horizontalInset))
        let contentWidth = max(1, cardWidth - (2 * cardPadding))
        var y = verticalInset
        for card in cards {
            let height = cardHeight(card, cardWidth: cardWidth)
            card.cardView.frame = CGRect(x: horizontalInset, y: y, width: cardWidth, height: height)
            var textY = cardPadding
            let titleHeight = textHeight(card.title, font: titleFont, width: contentWidth)
            card.titleLabel.frame = CGRect(x: cardPadding, y: textY, width: contentWidth, height: titleHeight)
            textY += titleHeight
            if !card.body.isEmpty {
                textY += 6
                let bodyHeight = textHeight(card.body, font: bodyFont, width: contentWidth)
                card.bodyLabel.frame = CGRect(x: cardPadding, y: textY, width: contentWidth, height: bodyHeight)
                textY += bodyHeight
            }
            if let button = card.button {
                textY += 12
                button.sizeToFit()
                button.frame = CGRect(x: cardPadding, y: textY,
                                      width: min(contentWidth, max(80, button.bounds.width)),
                                      height: buttonHeight)
            }
            y += height + cardSpacing
        }
    }

    @objc private func actionTapped(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < cards.count else { return }
        let action = cards[sender.tag].action.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case "openSources":
            TabBarController.singleton?.selectedIndex = 1
        case "openPackages":
            TabBarController.singleton?.selectedIndex = 2
        default:
            _ = FeaturedButton.processAction(action, parentViewController: parentViewController, openExternal: false)
        }
    }
}
