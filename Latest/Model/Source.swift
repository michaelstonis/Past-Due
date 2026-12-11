//
//  Source.swift
//  Latest
//
//  Created by Max Langer on 14.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import AppKit

extension App {
	
	/// The source of update information.
	enum Source: String, Equatable {
		/// No known source had information about this app. It is unsupported by the update checker.
		case none
		
		/// The Sparkle Updater is the update source.
		case sparkle
		
		/// The Mac App Store is the update source.
		case appStore
		
		/// Homebrew is the update source.
		case homebrew
		
		/// The icon representing the source.
		var sourceIcon: NSImage? {
			switch self {
			case .none:
				return nil
			case .sparkle:
				return NSImage(named: "sparkle")
			case .appStore:
				return NSImage(named: "appstore")
			case .homebrew:
				return NSImage(named: "brew")
			}
		}
		
		/// The name of the source.
		var sourceName: String? {
			switch self {
			case .none:
				return nil
			case .sparkle:
				return NSLocalizedString("WebSource", comment: "The source name for apps loaded from third-party websites.")
			case .appStore:
				return NSLocalizedString("AppStoreSource", comment: "The source name of apps loaded from the App Store.")
			case .homebrew:
				return NSLocalizedString("HomebrewSource", comment: "The source name for apps checked via the Homebrew package manager.")
				
			}
		}
	}
}

// MARK: - Support State

extension App.Source {
	/// Possible states for whether a source is supported by the app.
	enum SupportState {
		/// The source is fully supported, including in-app updates.
		case full
		
		/// There is some update information available, but it may be incomplete. In-app updates do not work.
		case limited
		
		/// The source is unknown and no update information is available.
		case none
	}
	
	/// Whether the source is supported by the app.
	var supportState: SupportState {
		switch self {
		case .none:
			return .none
		case .sparkle, .appStore:
			return .full
		case .homebrew:
			return .limited
		}
	}
}


// MARK: Accessors

extension App.Source.SupportState {
	/// Returns an SF Symbol status indicator image with semantic color tinting for the given support state.
	var statusImage: NSImage {
		let symbolName: String
		let color: NSColor
		switch self {
		case .full:
			symbolName = "checkmark.circle.fill"
			color = .systemGreen
		case .limited:
			symbolName = "arrow.up.forward.circle.fill"
			color = .systemOrange
		case .none:
			symbolName = "minus.circle.fill"
			color = .secondaryLabelColor
		}
		return Self.symbolImage(named: symbolName, tintColor: color)
	}
	
	static func symbolImage(named symbolName: String, tintColor: NSColor, pointSize: CGFloat = 13) -> NSImage {
		let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
			.applying(NSImage.SymbolConfiguration(hierarchicalColor: tintColor))
		if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
			return symbol
		}
		return NSImage(named: NSImage.statusNoneName)!
	}
	
	/// Returns a label briefly describing the given status.
	var label: String {
		switch self {
		case .full: NSLocalizedString("SupportedLabel", comment: "A label used for apps which are fully supported by Latest.")
		case .limited: NSLocalizedString("LimitedSupportLabel", comment: "A label used for apps which are partially supported by Latest.")
		case .none: NSLocalizedString("UnsupportedLabel", comment: "A label used for apps which are not supported by Latest.")
		}
	}
	
	/// A more compact version of the label describing the given status.
	var compactLabel: String {
		switch self {
		case .full: NSLocalizedString("SupportedCompactLabel", comment: "A compact label used for apps which are fully supported by Latest.")
		case .limited: NSLocalizedString("LimitedSupportCompactLabel", comment: "A compact label used for apps which are partially supported by Latest.")
		case .none: NSLocalizedString("UnsupportedCompactLabel", comment: "A compact label used for apps which are not supported by Latest.")
		}
	}
}
