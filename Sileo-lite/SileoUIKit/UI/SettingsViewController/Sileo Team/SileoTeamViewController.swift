//
//  SileoTeamViewController.swift
//  Sileo
//
//  Created by Amy on 08/05/2021.
//  Copyright © 2021 Amy While. All rights reserved.
//

import UIKit

/// Local-only acknowledgements screen. It keeps the original table/cell design
/// but never asks Sileo's servers for the team list.
class SileoTeamViewController: UITableViewController {

    var socials = SileoCredits.socials

    override func viewDidLoad() {
        super.viewDidLoad()

        navigationItem.title = String(localizationKey: "Sileo_Team")
        self.tableView.separatorColor = .sileoSeparatorColor
        self.tableView.backgroundColor = .sileoBackgroundColor
        self.tableView.delegate = self
        self.tableView.dataSource = self
        self.tableView.tableFooterView = UIView()

        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
    }

    @objc func updateSileoColors() {
        self.tableView.separatorColor = .sileoSeparatorColor
        self.tableView.backgroundColor = .sileoBackgroundColor
        self.tableView.reloadData()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        self.updateSileoColors()
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        2
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? socials.count : 1
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 1 ? "Full Acknowledgements" : nil
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            return "Sileo-lite is developed by HayaraLV. This page credits the original Sileo interface and the third-party projects whose work Sileo-lite builds on."
        }
        return "The full acknowledgements and license notes open in the original license viewer. All credits are bundled in the app."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = GithubSocialCell()
            cell.social = socials[indexPath.row]
            return cell
        }
        let cell = SileoTableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = "Acknowledgements & Licenses"
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if indexPath.section == 1 {
            let license = SourceLicense(name: "Acknowledgements & Licenses", licenseText: SileoCredits.fullText)
            navigationController?.pushViewController(LicenseViewController(with: license), animated: true)
        } else {
            UIApplication.shared.open(socials[indexPath.row].twitter)
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
