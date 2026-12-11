//
//  File.swift
//  Latest
//
//  Created by Max Langer on 05.01.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Cocoa

/// The combined representation of an app bundle and its associated update information.
class App {
	
	/// The bundle of the locally available app.
	let bundle: App.Bundle
	
	/// The result of an attempted update fetch operation.
	private let updateResult: Result<Update, Error>?
	
	/// Whether the app is ignored.
	let isIgnored: Bool
	
	/// Optional specific remote version that the user chose to skip until a newer version is released.
	let skippedVersion: Version?
	
	
	// MARK: - Initialization
	
	/// Initializes the app with the given parameters.
	init(bundle: App.Bundle, update: Result<Update, Error>?, isIgnored: Bool, skippedVersion: Version? = nil) {
		self.bundle = bundle
		self.updateResult = Self.sanitize(update: update, for: bundle)
		self.isIgnored = isIgnored
		self.skippedVersion = skippedVersion
	}
	
	/// Returns a new app object with an updated bundle.
	func with(bundle: Bundle) -> App {
		return App(bundle: bundle, update: self.updateResult, isIgnored: self.isIgnored, skippedVersion: self.skippedVersion)
	}
	
	/// Returns a new app object with an updated ignored state.
	func with(ignoredState: Bool) -> App {
		return App(bundle: self.bundle, update: self.updateResult, isIgnored: ignoredState, skippedVersion: self.skippedVersion)
	}
	
	/// Returns a new app object with an updated skipped version.
	func with(skippedVersion: Version?) -> App {
		return App(bundle: self.bundle, update: self.updateResult, isIgnored: self.isIgnored, skippedVersion: skippedVersion)
	}
	
	
	// MARK: - Sanitization
	
	/// Sanitizes the update result for the given app bundle.
	///
	/// Used to clean up version information based on information provided by the app bundle.
	private static func sanitize(update: Result<Update, Error>?, for bundle: App.Bundle) -> Result<Update, Error>? {
		guard let update = try? update?.get() else {
			return update
		}
		
		return .success(update.sanitized(for: bundle))
	}
	
}

/// Convenience access to underlying properties.
extension App {
	
	private var update: Update? {
		switch updateResult {
		case .success(let update):
			return update
		default:
			return nil
		}
	}
	
	var error: Error? {
		switch updateResult {
		case .failure(let error):
			return error
		default:
			return nil
		}
	}
	
	/// Whether an update check has completed for this app in the current session.
	var hasBeenChecked: Bool {
		return updateResult != nil
	}

	
	// MARK: - Bundle Properties
	
	// The version currently present on the users computer
	var version: Version {
		return self.bundle.version
	}
	
	/// The display name of the app
	var name: String {
		return self.bundle.name
	}
	
	/// The bundle identifier of the app
	var identifier: Bundle.Identifier {
		return self.bundle.identifier
	}
	
	var bundleIdentifier: String {
		return self.bundle.bundleIdentifier
	}
	
	/// The url of the app on the users computer
	var fileURL: URL {
		return self.bundle.fileURL
	}

	/// The overall source the update is being fetched from.
	var source: Source {
		return update?.source ?? bundle.source
	}
	
	/// Whether the app can be updated within Latest.
	var supported: Bool {
		return self.source != .none
	}
	
	/// Whether this item is directly managed by a local Homebrew installation (or another enabled CLI package manager).
	var isManagedByHomebrew: Bool {
		if bundle.isHomebrewFormula {
			return true
		}
		if source == .homebrew && usesBuiltInUpdater {
			return true
		}
		return HomebrewUpdateOperation.isBundleInCaskroom(bundle)
	}
	
	/// The package manager kind for items displayed in the lower Packages/Homebrew section, or `nil` for regular macOS apps.
	var packageKind: HomebrewUpdateOperation.PackageKind? {
		guard isManagedByHomebrew else { return nil }
		if let token = bundle.homebrewFormulaToken {
			return HomebrewUpdateOperation.parsePackageToken(token).kind
		}
		return .cask
	}
	
	/// Whether this package's source is currently enabled in Settings (`Settings → General → Packages`).
	var isPackageSourceEnabled: Bool {
		guard let kind = packageKind else { return true }
		return kind.isEnabled()
	}
	
	/// Whether updates for this app/package should be counted in the app's displayed update badges (window subtitle, Dock badge, menu bar, notifications).
	var isCountedInAppBadge: Bool {
		guard let kind = packageKind else { return true }
		return kind.isEnabled() && kind.isCounted()
	}
	
	/// The effective support state for this app, distinguishing Caskroom/Formula-managed Homebrew packages (`.full`)
	/// from external web-downloaded apps that only use Homebrew's catalog for version comparison (`.limited`).
	var supportState: Source.SupportState {
		guard supported else { return .none }
		if isManagedByHomebrew || usesBuiltInUpdater || source == .sparkle || source == .appStore {
			return .full
		}
		return .limited
	}
	
	/// A meaningful SF Symbol status image where shape indicates update source/mechanism
	/// and color consistently indicates update state:
	/// - Blue: update available & ready to install in-app
	/// - Orange: update available externally (manual update)
	/// - Green: up to date
	/// - Gray: untracked, ignored, or skipped
	var statusIndicatorImage: NSImage {
		if isIgnored {
			return Source.SupportState.symbolImage(named: "eye.slash.circle.fill", tintColor: .secondaryLabelColor)
		}
		if isCurrentUpdateSkipped {
			return Source.SupportState.symbolImage(named: "forward.circle.fill", tintColor: .secondaryLabelColor)
		}
		
		let symbolName: String
		switch supportState {
		case .full:
			if source == .appStore {
				symbolName = "bag.circle.fill"
			} else if isManagedByHomebrew {
				symbolName = "shippingbox.circle.fill"
			} else {
				symbolName = "checkmark.circle.fill"
			}
		case .limited:
			symbolName = "arrow.up.forward.circle.fill"
		case .none:
			symbolName = "minus.circle.fill"
		}
		
		let tintColor: NSColor
		switch supportState {
		case .none:
			tintColor = .secondaryLabelColor
		case .limited:
			tintColor = updateAvailable ? .systemOrange : .systemGreen
		case .full:
			tintColor = updateAvailable ? .systemBlue : .systemGreen
		}
		
		return Source.SupportState.symbolImage(named: symbolName, tintColor: tintColor)
	}
	
	/// A concise, source-specific badge label for the detail header.
	var statusCompactLabel: String {
		if isIgnored {
			return NSLocalizedString("IgnoredCompactLabel", value: "Ignored", comment: "Compact status badge for an ignored app.")
		}
		if isCurrentUpdateSkipped {
			return NSLocalizedString("SkippedCompactLabel", value: "Skipped", comment: "Compact status badge when the latest update version is skipped.")
		}
		switch supportState {
		case .full:
			if source == .appStore {
				return NSLocalizedString("AppStoreCompactLabel", value: "App Store", comment: "Compact status badge for Mac App Store apps.")
			}
			if let kind = packageKind {
				switch kind {
				case .cask, .formula: return "Homebrew"
				case .npmGlobal: return "npm"
				case .uvTool: return "uv / pipx"
				case .cargo: return "Cargo"
				case .macports: return "MacPorts"
				case .nix: return "Nix"
				}
			}
			return NSLocalizedString("AutoUpdateCompactLabel", value: "In-App Updates", comment: "Compact status badge for apps supporting automatic in-app updates.")
		case .limited:
			if bundle.isSetappBundle {
				return "Setapp"
			}
			return NSLocalizedString("ExternalUpdateCompactLabel", value: "External Update", comment: "Compact status badge for apps that track versions but update externally.")
		case .none:
			return NSLocalizedString("NotTrackedCompactLabel", value: "Not Tracked", comment: "Compact status badge for unsupported apps.")
		}
	}
	
	/// Human-readable description of the update source for tooltips and the status info popover.
	var statusSourceSummary: String {
		switch supportState {
		case .full:
			if source == .appStore {
				return "Mac App Store"
			}
			if let kind = packageKind {
				return kind.displayLabel
			}
			return "Sparkle Update Feed"
		case .limited:
			if bundle.isSetappBundle {
				return "Setapp"
			}
			return "Homebrew Cask Catalog"
		case .none:
			return "No Update Source Detected"
		}
	}
	
	/// Multi-line descriptive tooltip explaining both how this app is tracked and its current update state.
	var statusTooltip: String {
		var lines = [String]()
		if isIgnored {
			lines.append("Ignored — Excluded from update counts.")
		} else if isCurrentUpdateSkipped, let skipped = skippedVersion?.versionNumber ?? skippedVersion?.buildNumber {
			lines.append("Version \(skipped) skipped — You will be notified when a newer version arrives.")
		} else if updateAvailable, let info = localizedVersionInformation {
			lines.append("Update Available — \(info.combined(includeNew: true))")
		} else if supported {
			lines.append("Up to Date")
		}
		
		switch supportState {
		case .full:
			if source == .appStore {
				lines.append("Mac App Store — Updates are downloaded and installed directly.")
			} else if let kind = packageKind {
				lines.append("Managed by \(kind.displayLabel) — Past Due can upgrade this package directly in the terminal.")
			} else {
				lines.append("Full Support (Sparkle) — Past Due can download and install updates directly.")
			}
		case .limited:
			if bundle.isSetappBundle {
				lines.append("Setapp — Past Due tracks new versions; updates are installed via Setapp.")
			} else {
				let updater = externalUpdaterName ?? name
				lines.append("External Updates Only (Homebrew Catalog) — Past Due detects new versions, but updates must be installed in \(updater).")
			}
		case .none:
			lines.append("Not Tracked — No Sparkle feed, App Store receipt, or Homebrew cask found for this app.")
		}
		return lines.joined(separator: "\n")
	}
	
	/// The date of the app when it was last updated.
	var updateDate: Date {
		return self.update?.date ?? self.bundle.modificationDate
	}

	
	// MARK: - Update Properties
	
	/// The newest version of the app available for download.
	var remoteVersion: Version? {
		return self.update?.remoteVersion
	}
	
	/// The release date of the update
	var latestUpdateDate : Date? {
		return self.update?.date
	}
	
	/// The release notes of the update
	var releaseNotes: Update.ReleaseNotes? {
		return self.update?.releaseNotes
	}
	
	/// Whether the currently available remote update matches the user's skipped version.
	var isCurrentUpdateSkipped: Bool {
		guard let skippedVersion, let remoteVersion = self.update?.remoteVersion, self.update?.updateAvailable == true else {
			return false
		}
		return remoteVersion <= skippedVersion
	}
	
	/// Whether an update is available for the given app (excluding a skipped version).
	var updateAvailable: Bool {
		guard self.update?.updateAvailable == true else { return false }
		return !isCurrentUpdateSkipped
	}
	
	/// Whether the app is currently being updated.
	var isUpdating: Bool {
		return self.update?.isUpdating ?? false
	}
	
	/// Whether the update is performed using a built in updater.
	var usesBuiltInUpdater: Bool {
		return self.update?.usesBuiltInUpdater ?? false
	}
	
	/// The name of the external updater used to update this app.
	///
	/// Returns `nil` if `usesBuiltInUpdater` is `true`.
	var externalUpdaterName: String? {
		return self.update?.externalUpdaterName
	}
	
	/// Updates the app. This is a sub-classing hook. The default implementation opens the app.
	final func performUpdate(isBulkUpdate: Bool = false) {
		self.update?.perform(isBulkUpdate: isBulkUpdate)
	}
	
	/// Cancels the ongoing app update.
	func cancelUpdate() {
		self.update?.cancelUpdate()
	}
	
	
	// MARK: - Actions
	
	/// Opens the app
	func open() {
		bundle.open()
	}
	
	/// Reveals the app at a given index in Finder
	func showInFinder() {
		NSWorkspace.shared.activateFileViewerSelecting([self.fileURL])
	}

	
	// MARK: - Display Utilities
	
	/// Returns an attributed string that highlights a given search query within this app's name.
	func highlightedName(for query: String?) -> NSAttributedString {
		let name = bundle.name
		let attributedName = NSMutableAttributedString(string: name)
		
		if let queryString = query, let selectedRange = name.range(of: queryString, options: .caseInsensitive) {
			attributedName.addAttribute(.foregroundColor, value: NSColor(resource: .fadedSearchText), range: NSMakeRange(0, name.count))
			attributedName.removeAttribute(.foregroundColor, range: NSRange(selectedRange, in: name))
		}
		
		return attributedName
	}

}

// MARK: -  Version String Handling

extension App {
	
	/// A container holding the current and new version information
	struct DisplayableVersionInformation {
		
		/// The localized version of the app present on the computer
		var current: String {
			return String(format:  NSLocalizedString("LocalVersionFormat", comment: "The current version of an localy installed app. The placeholder %@ will be filled with the version number."), "\(self.rawCurrent)")
		}
		
		/// The new available version of the app
		var new: String? {
			if let new = self.rawNew {
				return String(format: NSLocalizedString("RemoteVersionFormat", comment: "The most recent version available for an app. The placeholder %@ will be filled with the version number."), "\(new)")
			}
			
			return nil
		}

		/// Returns version string by optionally combining the current and new version.
		func combined(includeNew: Bool) -> String {
			if let rawNew, includeNew, rawCurrent != rawNew {
				String(format: NSLocalizedString("CombinedVersionFormat", comment: "Text for the current version number with option to update to a newer one, e.g. 'Version: 1.2.2 -> 1.2.3'. Has two parameters, the first being the current version, the second being the next version."), rawCurrent, rawNew)
			} else {
				String(format: NSLocalizedString("SingleCombinedVersionFormat", comment: "Text for the given version number, e.g. 'Version: 1.2.3'"), rawCurrent)
			}
		}
		
		fileprivate var rawCurrent: String
		fileprivate var rawNew: String?
		
	}
	
	/// Returns localized version information.
	var localizedVersionInformation: DisplayableVersionInformation? {
		let newVersion = update?.remoteVersion
		let currentVersion = self.bundle.version
		var versionInformation: DisplayableVersionInformation?
		
		if let v = currentVersion.versionNumber, let nv = newVersion?.versionNumber {
			versionInformation = DisplayableVersionInformation(rawCurrent: v, rawNew: nv)
		
			// If the shortVersion string is identical, but the bundle version is different
			// Show the Bundle version in brackets like: "1.3 (21)"
			if update?.updateAvailable ?? false, v == nv, let v = currentVersion.buildNumber, let nv = newVersion?.buildNumber {
				versionInformation?.rawCurrent += " (\(v))"
				versionInformation?.rawNew! += " (\(nv))"
			}
		} else if let v = currentVersion.buildNumber, let nv = newVersion?.buildNumber {
			versionInformation = DisplayableVersionInformation(rawCurrent: v, rawNew: nv)
		} else if let v = currentVersion.versionNumber ?? currentVersion.buildNumber {
			versionInformation = DisplayableVersionInformation(rawCurrent: v, rawNew: nil)
		}
		
		return versionInformation
	}
	
}

extension App: Hashable {
	
	static func ==(lhs: App, rhs: App) -> Bool {
		return lhs.identifier == rhs.identifier && lhs.version == rhs.version
	}
	
	/// Exclude the number of apps from the function
	func hash(into hasher: inout Hasher) {
		hasher.combine(self.identifier)
	}

}

extension App: CustomDebugStringConvertible {
	var debugDescription: String {
		return "App:\n\t- Bundle: \(self.bundle)\n\t- Update: \(self.update?.debugDescription ?? "None"))"
		
	}
}
