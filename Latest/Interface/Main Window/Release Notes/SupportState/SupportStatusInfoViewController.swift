//
//  SupportStatusInfoViewController.swift
//  Latest
//
//  Created by Max Langer on 15.02.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

import Cocoa

/// View explaining the support state of the given app.
class SupportStatusInfoViewController: NSViewController {
	
	/// The app for which the support state is explained.
	var app: App? {
		didSet {
			guard isViewLoaded else { return }
			updateUI()
		}
	}
	

	// MARK: - Interface
	
	@IBOutlet private weak var statusImageView: NSImageView!
	@IBOutlet private weak var titleLabel: NSTextField!
	@IBOutlet private weak var descriptionLabel: NSTextField!
	
	@IBOutlet private weak var reportIssueButton: NSButton!
	
	override func viewDidLoad() {
		super.viewDidLoad()
		
		updateUI()
	}
	
	private func updateUI() {
		guard let app else { return }
		
		statusImageView.image = app.statusIndicatorImage
		titleLabel.stringValue = "\(app.statusCompactLabel) · \(app.statusSourceSummary)"
		
		switch app.supportState {
		case .none:
			descriptionLabel.stringValue = NSLocalizedString("NoSupportDescription", comment: "Description for apps without support.")
			reportIssueButton.isHidden = true
		case .limited:
			let base = NSLocalizedString("LimitedSupportDescription", comment: "Description for apps with limited support.")
			if app.bundle.isSetappBundle {
				descriptionLabel.stringValue = "\(base)\n\nSource: Setapp. Past Due detects new versions and opens Setapp to install them."
			} else {
				descriptionLabel.stringValue = "\(base)\n\nSource: Homebrew Cask Catalog. Reinstalling this app via Homebrew Cask enables one-click updates inside Past Due."
			}
			reportIssueButton.isHidden = true
		case .full:
			let base = NSLocalizedString("FullSupportDescription", comment: "Description for apps with full support.")
			descriptionLabel.stringValue = "\(base)\n\nSource: \(app.statusSourceSummary)."
			reportIssueButton.isHidden = false
		}
	}
	
	// MARK: - Actions
	
	/// Opens the issue page on GitHub.
	@IBAction func reportIssue(_ sender: NSButton) {
		NSWorkspace.shared.open(URL(string: "https://github.com/michaelstonis/Past-Due/issues")!)
	}
}
