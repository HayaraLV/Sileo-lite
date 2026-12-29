import UIKit
import SafariServices

/// Launch greeting backed by the GitHub Pages library. The carousel of live
/// cards is intentionally read-only: this screen never downloads or installs
/// a package. It mirrors what is published at hayaralv.github.io/Sileo-lite/.
@MainActor
final class SileoLiteWelcomeViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let eyebrowLabel = UILabel()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let noticeLabel = UILabel()
    private let libraryTitleLabel = UILabel()
    private let librarySummaryLabel = UILabel()
    private let libraryStatusLabel = UILabel()
    private let packagesStack = UIStackView()

    private var loadTask: Task<Void, Never>?
    private var libraryIndex: SileoLiteLibraryIndex?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .sileoBackgroundColor
        configurePresentation()
        buildLayout()
        apply(welcome: SileoLiteLibrary.fallbackWelcome, library: nil)
        loadRemote()
    }

    deinit {
        loadTask?.cancel()
    }

    private func configurePresentation() {
        modalPresentationStyle = .pageSheet
        isModalInPresentation = false
        if let sheet = sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
            sheet.prefersScrollingExpandsWhenScrolledToEdge = true
            sheet.preferredCornerRadius = 28
        }
    }

    private func buildLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 18
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 22),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -22),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -44)
        ])

        contentStack.addArrangedSubview(brandHeader())
        contentStack.setCustomSpacing(26, after: contentStack.arrangedSubviews[0])

        eyebrowLabel.font = .systemFont(ofSize: 11, weight: .heavy)
        eyebrowLabel.textColor = .sileoLabel
        eyebrowLabel.numberOfLines = 0
        contentStack.addArrangedSubview(eyebrowLabel)
        contentStack.setCustomSpacing(10, after: eyebrowLabel)

        titleLabel.font = .systemFont(ofSize: 34, weight: .heavy)
        titleLabel.textColor = .sileoLabel
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityIdentifier = "welcome-title"
        contentStack.addArrangedSubview(titleLabel)
        contentStack.setCustomSpacing(14, after: titleLabel)

        messageLabel.font = .systemFont(ofSize: 16, weight: .regular)
        messageLabel.textColor = .sileoLabel
        messageLabel.numberOfLines = 0
        contentStack.addArrangedSubview(messageLabel)

        noticeLabel.font = .systemFont(ofSize: 13, weight: .medium)
        noticeLabel.textColor = .systemOrange
        noticeLabel.numberOfLines = 0
        let noticeCard = UIView()
        noticeCard.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.10)
        noticeCard.layer.cornerRadius = 14
        noticeCard.layer.borderWidth = 1
        noticeCard.layer.borderColor = UIColor.systemOrange.withAlphaComponent(0.30).cgColor
        noticeCard.addSubview(noticeLabel)
        noticeLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            noticeLabel.topAnchor.constraint(equalTo: noticeCard.topAnchor, constant: 14),
            noticeLabel.leadingAnchor.constraint(equalTo: noticeCard.leadingAnchor, constant: 14),
            noticeLabel.trailingAnchor.constraint(equalTo: noticeCard.trailingAnchor, constant: -14),
            noticeLabel.bottomAnchor.constraint(equalTo: noticeCard.bottomAnchor, constant: -14)
        ])
        contentStack.addArrangedSubview(noticeCard)

        contentStack.addArrangedSubview(libraryCard())
        contentStack.setCustomSpacing(20, after: contentStack.arrangedSubviews.last!)
        contentStack.addArrangedSubview(buttonRow())
    }

    private func brandHeader() -> UIView {
        let icon = UIImageView(image: UIImage(systemName: "shippingbox.fill"))
        icon.tintColor = .sileoLabel
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        let iconBox = UIView()
        iconBox.backgroundColor = .sileoContentBackgroundColor
        iconBox.layer.cornerRadius = 15
        iconBox.layer.borderWidth = 1
        iconBox.layer.borderColor = UIColor.sileoSeparatorColor.cgColor
        iconBox.addSubview(icon)
        NSLayoutConstraint.activate([
            iconBox.widthAnchor.constraint(equalToConstant: 54),
            iconBox.heightAnchor.constraint(equalToConstant: 54),
            icon.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 26),
            icon.heightAnchor.constraint(equalToConstant: 26)
        ])

        let name = UILabel()
        name.text = "SILEO-LITE"
        name.font = .systemFont(ofSize: 15, weight: .heavy)
        name.textColor = .sileoLabel
        let byline = UILabel()
        byline.text = "HayaraLV · GitHub Pages library"
        byline.font = .systemFont(ofSize: 12, weight: .medium)
        byline.textColor = .sileoLabel
        let labels = UIStackView(arrangedSubviews: [name, byline])
        labels.axis = .vertical
        labels.spacing = 3

        let row = UIStackView(arrangedSubviews: [iconBox, labels])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        return row
    }

    private func libraryCard() -> UIView {
        let card = UIView()
        card.backgroundColor = .sileoContentBackgroundColor
        card.layer.cornerRadius = 18
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.sileoSeparatorColor.cgColor

        libraryTitleLabel.font = .systemFont(ofSize: 19, weight: .bold)
        libraryTitleLabel.textColor = .sileoLabel
        libraryTitleLabel.numberOfLines = 0
        librarySummaryLabel.font = .systemFont(ofSize: 13, weight: .regular)
        librarySummaryLabel.textColor = .sileoLabel
        librarySummaryLabel.numberOfLines = 0
        libraryStatusLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        libraryStatusLabel.textColor = .sileoLabel
        libraryStatusLabel.numberOfLines = 0
        packagesStack.axis = .vertical
        packagesStack.spacing = 12

        let stack = UIStackView(arrangedSubviews: [libraryTitleLabel, librarySummaryLabel, libraryStatusLabel, packagesStack])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
        return card
    }

    private func buttonRow() -> UIView {
        var libraryConfiguration = UIButton.Configuration.filled()
        libraryConfiguration.title = "Open Library"
        libraryConfiguration.image = UIImage(systemName: "safari.fill")
        libraryConfiguration.imagePadding = 7
        libraryConfiguration.cornerStyle = .capsule
        libraryConfiguration.baseBackgroundColor = .sileoLabel
        libraryConfiguration.baseForegroundColor = .sileoBackgroundColor
        let libraryButton = UIButton(configuration: libraryConfiguration)
        libraryButton.accessibilityIdentifier = "welcome-open-library"
        libraryButton.addTarget(self, action: #selector(openLibrary), for: .touchUpInside)

        var continueConfiguration = UIButton.Configuration.bordered()
        continueConfiguration.title = "Continue"
        continueConfiguration.cornerStyle = .capsule
        continueConfiguration.baseForegroundColor = .sileoLabel
        let continueButton = UIButton(configuration: continueConfiguration)
        continueButton.accessibilityIdentifier = "welcome-continue"
        continueButton.addTarget(self, action: #selector(continueToApp), for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [libraryButton, continueButton])
        row.axis = .horizontal
        row.spacing = 10
        row.distribution = .fillEqually
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true
        return row
    }

    private func loadRemote() {
        loadTask?.cancel()
        libraryStatusLabel.text = "Loading the latest library…"
        loadTask = Task { @MainActor [weak self] in
            async let welcomeRequest = SileoLiteLibrary.fetchWelcome()
            async let libraryRequest = SileoLiteLibrary.fetchLibrary()
            let (welcome, library) = await (welcomeRequest, libraryRequest)
            guard !Task.isCancelled, let self else { return }
            self.apply(welcome: welcome, library: library)
        }
    }

    private func apply(welcome: SileoLiteWelcome, library: SileoLiteLibraryIndex?) {
        eyebrowLabel.text = welcome.eyebrow.uppercased()
        titleLabel.text = welcome.title
        messageLabel.text = welcome.message
        noticeLabel.text = welcome.notice
        libraryTitleLabel.text = welcome.libraryTitle
        librarySummaryLabel.text = welcome.librarySummary
        libraryIndex = library
        renderPackages()
        if let library {
            AppLog.shared.log(.info, .app, "Welcome library loaded",
                              detail: "\(library.packages.count) package(s) from the public library")
        }
    }

    private func renderPackages() {
        packagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let libraryIndex else {
            if libraryStatusLabel.text?.isEmpty ?? true {
                libraryStatusLabel.text = "Loading the latest library…"
            }
            return
        }
        if libraryIndex.packages.isEmpty {
            libraryStatusLabel.text = "The library is offline right now. Open the site to browse the current packages."
            return
        }
        let visible = libraryIndex.packages.prefix(5)
        libraryStatusLabel.text = "\(libraryIndex.packages.count) package(s) on the site"
        for package in visible {
            packagesStack.addArrangedSubview(packageRow(package))
        }
        if libraryIndex.packages.count > visible.count {
            let more = UILabel()
            more.text = "+ \(libraryIndex.packages.count - visible.count) more on the library site"
            more.font = .systemFont(ofSize: 12, weight: .semibold)
            more.textColor = .sileoLabel
            packagesStack.addArrangedSubview(more)
        }
    }

    private func packageRow(_ package: SileoLiteLibraryPackage) -> UIView {
        let name = UILabel()
        name.text = package.name
        name.font = .systemFont(ofSize: 14, weight: .semibold)
        name.textColor = .sileoLabel
        name.numberOfLines = 0
        let meta = UILabel()
        var metaText = "\(package.category) · v\(package.version)"
        if package.activation == "action" {
            metaText += " · one-shot"
        } else if package.configCount > 0 {
            metaText += " · \(package.configCount) parameter(s)"
        }
        meta.text = metaText
        meta.font = .systemFont(ofSize: 11, weight: .medium)
        meta.textColor = .sileoLabel
        meta.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [name, meta])
        stack.axis = .vertical
        stack.spacing = 2
        return stack
    }

    @objc private func openLibrary() {
        let safari = SFSafariViewController(url: SileoLiteLibrary.websiteURL)
        safari.preferredControlTintColor = .sileoLabel
        present(safari, animated: true)
    }

    @objc private func continueToApp() {
        dismiss(animated: true)
    }
}
