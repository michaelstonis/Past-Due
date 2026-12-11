//
//  UpdateCell.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 The cell that is used in the list of available updates
 */
class UpdateCell: NSTableCellView {
	
	// MARK: - View Lifecycle
	
	/// The label displaying the current version of the app
	@IBOutlet private weak var nameTextField: NSTextField!

    /// The label displaying the current version of the app
    @IBOutlet private weak var currentVersionTextField: NSTextField!
    
    /// The label displaying the newest version available for the app
    @IBOutlet private weak var newVersionTextField: NSTextField!
	
	/// The stack view holding the cells contents.
	@IBOutlet private weak var contentStackView: NSStackView!
	
	/// Label displaying the last modified/update date for the app.
	@IBOutlet private weak var dateTextField: NSTextField!
	
	/// The button handling the update of the app.
	@IBOutlet private weak var updateButton: UpdateButton!
	
	/// Image view displaying a status indicator for the support status of the app.
	@IBOutlet private weak var supportStateImageView: NSImageView!
	
	override func awakeFromNib() {
		super.awakeFromNib()
		if let trailingStack = dateTextField?.superview as? NSStackView {
			trailingStack.spacing = 6
		}
	}
	
	
	// MARK: - Update Progress
	
	/// The app represented by this cell
	var app: App? {
		willSet {
			// Remove observer from existing app
			if let app = self.app {
				UpdateQueue.shared.removeObserver(self, for: app.identifier)
			}
		}
		
		didSet {
			if let app = self.app {
				UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] progress in
					guard let self = self else { return }
					self.supportStateImageView.isHidden = !self.showSupportState
					self.applyUpdateProgress(progress)
				}
			}
		
			self.updateButton.app = self.app
			self.updateContents()
		}
	}
	
	var filterQuery: String? {
		didSet {
			if filterQuery != oldValue {
				self.updateTitle()
			}
		}
	}
	
	
	// MARK: - Utilities
	
	/// A date formatter for preparing the update date.
	private lazy var dateFormatter: DateFormatter = {
		let dateFormatter = DateFormatter()
		dateFormatter.timeStyle = .none
		dateFormatter.dateStyle = .short
		dateFormatter.doesRelativeDateFormatting = true
		
		return dateFormatter
	}()
	
	private func updateContents() {
		guard let app = self.app, let versionInformation = app.localizedVersionInformation else { return }
		
		self.updateTitle()
		
		// Update the contents of the cell
        self.currentVersionTextField.stringValue = versionInformation.current
		self.dateTextField.stringValue = dateFormatter.string(from: app.updateDate)
		self.applyUpdateProgress(UpdateQueue.shared.state(for: app.identifier))
		
		// Support state
		supportStateImageView.isHidden = !showSupportState
		if showSupportState {
			supportStateImageView.image = app.statusIndicatorImage
			supportStateImageView.toolTip = app.statusTooltip
		}
	}
	
	private func applyUpdateProgress(_ progress: UpdateOperation.ProgressState) {
		guard let app = self.app else { return }
		if progress.isActive, let shortStatus = progress.shortStatusText {
			self.newVersionTextField.stringValue = shortStatus
			self.newVersionTextField.textColor = .controlAccentColor
			self.newVersionTextField.isHidden = false
		} else if case .error = progress {
			self.newVersionTextField.stringValue = progress.shortStatusText ?? "Update failed"
			self.newVersionTextField.textColor = .systemRed
			self.newVersionTextField.isHidden = false
		} else {
			self.newVersionTextField.stringValue = app.localizedVersionInformation?.new ?? ""
			self.newVersionTextField.textColor = .secondaryLabelColor
			self.newVersionTextField.isHidden = !app.updateAvailable
		}
	}
	
	/// Whether the status indicator for the apps support state should be visible.
	private var showSupportState: Bool {
		guard let app else { return false }
		
		let isUpdating = switch UpdateQueue.shared.state(for: app.identifier) {
		case .none, .error: false
		default : true
		}
		
		return !isUpdating && (AppListSettings.shared.includeAppsWithLimitedSupport || AppListSettings.shared.includeUnsupportedApps)
	}
	    
	private func updateTitle() {
		self.nameTextField.attributedStringValue = self.app?.highlightedName(for: self.filterQuery) ?? NSAttributedString()
	}
}
