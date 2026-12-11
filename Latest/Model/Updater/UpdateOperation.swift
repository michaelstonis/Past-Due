//
//  UpdateOperation.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

import Foundation

/// The abstract update operation used for updating apps.
class UpdateOperation: StatefulOperation, @unchecked Sendable {
	
	/// Encapsulates different states that may be active during the update process.
	enum ProgressState {
		/// No update is occurring at the moment.
		case none
		
		/// The update is currently waiting to be executed. This may happen due to external constraints like the Mac App Store update queue.
		case pending
		
		/// The download is currently initializing. This may be fetching update information from a server.
		case initializing
		
		/// The new version is currently downloading. Loaded size defines the already downloaded bytes. Total size defines the final size of the download.
		case downloading(loadedSize: Int64, totalSize: Int64)
		
		/// The update is being extracted. The extraction progress is given.
		case extracting(progress: Double)
		
		/// The update is currently installing.
		case installing
		
		/// An error occurred during updating.
		case error(Error)
		
		/// The update is currently being cancelled.
		case cancelling
		
		/// Whether this state represents an actively running or queued update.
		var isActive: Bool {
			switch self {
			case .none, .error:
				return false
			case .pending, .initializing, .downloading, .extracting, .installing, .cancelling:
				return true
			}
		}
		
		/// Determinate progress fraction in `0...1` when known, or `nil` when indeterminate.
		var progressFraction: Double? {
			switch self {
			case .downloading(let loadedSize, let totalSize):
				guard totalSize > 0 else { return nil }
				return min(max(Double(loadedSize) / Double(totalSize), 0), 1) * 0.75
			case .extracting(let progress):
				guard progress > 0 else { return nil }
				return 0.75 + min(max(progress, 0), 1) * 0.25
			default:
				return nil
			}
		}
		
		/// Detailed human-readable progress text suitable for headers and tooltips.
		var statusText: String? {
			switch self {
			case .none:
				return nil
			case .pending:
				return NSLocalizedString("WaitingUpdateStatus", comment: "Update progress state of waiting to start an update")
			case .initializing:
				return NSLocalizedString("InitializingUpdateStatus", comment: "Update progress state of initializing an update")
			case .downloading(let loadedSize, let totalSize):
				if totalSize > 0 {
					let byteFormatter = ByteCountFormatter()
					byteFormatter.countStyle = .file
					let percent = Int((Double(loadedSize) / Double(totalSize) * 100).rounded())
					let formatString = NSLocalizedString("DownloadingUpdateStatus", comment: "Update progress state of downloading an update. The first %@ stands for the already downloaded bytes, the second one for the total amount of bytes. One expected output would be 'Downloading 3 MB of 21 MB'")
					let base = String.localizedStringWithFormat(formatString, byteFormatter.string(fromByteCount: loadedSize), byteFormatter.string(fromByteCount: totalSize))
					return "\(base) (\(percent)%)"
				}
				return NSLocalizedString("DownloadingGenericUpdateStatus", value: "Downloading update…", comment: "Update progress state when downloading without known total byte size.")
			case .extracting(let progress):
				if progress > 0 {
					let percent = Int((min(max(progress, 0), 1) * 100).rounded())
					return "\(NSLocalizedString("ExtractingUpdateStatus", comment: "Update progress state of extracting the downloaded update")) (\(percent)%)"
				}
				return NSLocalizedString("ExtractingUpdateStatus", comment: "Update progress state of extracting the downloaded update")
			case .installing:
				return NSLocalizedString("InstallingUpdateStatus", comment: "Update progress state of installing an update")
			case .error:
				return NSLocalizedString("FailedUpdateStatus", value: "Update failed", comment: "Short status when an app update fails.")
			case .cancelling:
				return NSLocalizedString("CancellingUpdateStatus", comment: "Update progress state of cancelling an update")
			}
		}
		
		/// Compact progress text suitable for sidebar list cells.
		var shortStatusText: String? {
			switch self {
			case .none:
				return nil
			case .pending:
				return NSLocalizedString("WaitingShortStatus", value: "Waiting…", comment: "Short update progress state when waiting in queue.")
			case .initializing:
				return NSLocalizedString("PreparingShortStatus", value: "Preparing…", comment: "Short update progress state when preparing update.")
			case .downloading(let loadedSize, let totalSize):
				if totalSize > 0 {
					let percent = Int((Double(loadedSize) / Double(totalSize) * 100).rounded())
					return "Downloading \(percent)%"
				}
				return "Downloading…"
			case .extracting(let progress):
				if progress > 0 {
					let percent = Int((min(max(progress, 0), 1) * 100).rounded())
					return "Extracting \(percent)%"
				}
				return "Extracting…"
			case .installing:
				return "Installing…"
			case .error:
				return NSLocalizedString("FailedUpdateStatus", value: "Update failed", comment: "Short status when an app update fails.")
			case .cancelling:
				return "Cancelling…"
			}
		}
	}
	
	/// The app that is updated by this operation.
	let bundleIdentifier: String
	
	/// The identifier of the updated app.
	let appIdentifier: App.Bundle.Identifier
	
	/// Whether this update operation must execute strictly one at a time relative to other serial operations
	/// (used to prevent concurrent CLI package manager lock/prefix conflicts across Homebrew, npm, uv, Cargo, MacPorts, and Nix).
	var requiresSerialExecution: Bool {
		return false
	}
	
	/// The handler forwarding the current progress state.
	var progressHandler: UpdateQueue.ProgressHandler? {
		didSet {
			// Notify immediately
			self.progressHandler?(self.appIdentifier)
		}
	}
	
		/// The current update state.
	var progressState: UpdateOperation.ProgressState = .pending {
		didSet {
			self.progressHandler?(self.appIdentifier)
		}
	}

	
	/// Initializes the operation with the given app and progress handler.
	init(bundleIdentifier: String, appIdentifier: App.Bundle.Identifier) {
		self.bundleIdentifier = bundleIdentifier
		self.appIdentifier = appIdentifier
	}
	
	
	// MARK: - Operation sub-classing
	
	override func execute() {
		self.progressState = .initializing
	}
	
	override func cancel() {
		super.cancel()
		self.progressState = .cancelling
	}
		
	override func finish() {
		if let error = self.error {
			self.progressState = .error(error)
		} else {
			self.progressState = .none
		}
		
		super.finish()
	}
	
}
