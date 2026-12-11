//
//  UpdateTerminalLog.swift
//  Latest
//
//  Copyright © 2026 Past Due. All rights reserved.
//

import Foundation

/// Thread-safe, live-streaming terminal log scoped per app/package (`App.Bundle.Identifier`)
/// shared between CLI update operations (Homebrew, npm, uv, Cargo, MacPorts, Nix, mas)
/// and the docked Update Terminal pane in the main window.
final class UpdateTerminalLog: @unchecked Sendable {
	
	enum EntryKind: Equatable {
		case command
		case output
		case error
		case success
		case info
	}
	
	struct Entry: Equatable {
		let timestamp: Date
		let kind: EntryKind
		let text: String
	}
	
	static let shared = UpdateTerminalLog()
	
	/// Posted on the main thread whenever log entries or active command state changes for an app.
	/// `userInfo["appIdentifier"]` contains the affected `App.Bundle.Identifier` when scoped to one app.
	static let didUpdateNotification = Notification.Name("UpdateTerminalLogDidUpdate")
	
	/// Posted on the main thread when a new CLI update command begins for an app.
	/// `userInfo["appIdentifier"]` contains the `App.Bundle.Identifier`.
	static let didStartCommandNotification = Notification.Name("UpdateTerminalLogDidStartCommand")
	
	private static let maxEntriesPerApp = 1000
	private static let ansiRegex = try? NSRegularExpression(
		pattern: #"\x1B(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-Z\\-_])"#,
		options: []
	)
	
	private let lock = NSLock()
	private var entriesByApp: [App.Bundle.Identifier: [Entry]] = [:]
	private var activeCountByApp: [App.Bundle.Identifier: Int] = [:]
	
	init() {}
	
	/// Returns buffered terminal entries for a specific app/package.
	func entries(for appIdentifier: App.Bundle.Identifier) -> [Entry] {
		lock.lock()
		defer { lock.unlock() }
		return entriesByApp[appIdentifier] ?? []
	}
	
	/// Whether any terminal entries exist for the given app/package.
	func hasEntries(for appIdentifier: App.Bundle.Identifier) -> Bool {
		lock.lock()
		defer { lock.unlock() }
		return !(entriesByApp[appIdentifier]?.isEmpty ?? true)
	}
	
	/// Whether a CLI command is currently running for the given app/package.
	func isRunning(for appIdentifier: App.Bundle.Identifier) -> Bool {
		lock.lock()
		defer { lock.unlock() }
		return (activeCountByApp[appIdentifier] ?? 0) > 0
	}
	
	/// Returns plain text of buffered terminal entries for a specific app/package.
	func plainText(for appIdentifier: App.Bundle.Identifier) -> String {
		entries(for: appIdentifier).map(\.text).joined()
	}
	
	/// Records the start of a CLI update command for `appIdentifier`, clearing any stale output from prior runs of that package.
	func beginCommand(for appIdentifier: App.Bundle.Identifier, appName: String, command: String) {
		let header = "$ \(command)\n"
		let entry = Entry(timestamp: Date(), kind: .command, text: header)
		lock.lock()
		activeCountByApp[appIdentifier, default: 0] += 1
		entriesByApp[appIdentifier] = [entry]
		lock.unlock()
		
		DispatchQueue.main.async {
			let info: [AnyHashable: Any] = ["appIdentifier": appIdentifier, "appName": appName, "command": command]
			NotificationCenter.default.post(name: Self.didStartCommandNotification, object: self, userInfo: info)
			NotificationCenter.default.post(name: Self.didUpdateNotification, object: self, userInfo: info)
		}
	}
	
	/// Appends a streamed chunk of stdout/stderr output from a running CLI process for `appIdentifier`.
	func appendOutput(_ rawText: String, for appIdentifier: App.Bundle.Identifier, isError: Bool = false) {
		let cleaned = Self.sanitizeTerminalOutput(rawText)
		guard !cleaned.isEmpty else { return }
		
		let entry = Entry(timestamp: Date(), kind: isError ? .error : .output, text: cleaned)
		lock.lock()
		appendLocked(entry, for: appIdentifier)
		lock.unlock()
		
		DispatchQueue.main.async {
			NotificationCenter.default.post(name: Self.didUpdateNotification, object: self, userInfo: ["appIdentifier": appIdentifier])
		}
	}
	
	/// Records completion of a CLI update command for `appIdentifier`.
	func endCommand(for appIdentifier: App.Bundle.Identifier, appName: String, exitCode: Int32, cancelled: Bool) {
		let entry: Entry
		if cancelled {
			entry = Entry(timestamp: Date(), kind: .info, text: "⊘ Cancelled update for \(appName)\n")
		} else if exitCode == 0 {
			entry = Entry(timestamp: Date(), kind: .success, text: "✓ Finished updating \(appName)\n")
		} else {
			entry = Entry(timestamp: Date(), kind: .error, text: "✗ Update for \(appName) failed (exit code \(exitCode))\n")
		}
		
		lock.lock()
		let remaining = max(0, (activeCountByApp[appIdentifier] ?? 0) - 1)
		if remaining == 0 {
			activeCountByApp.removeValue(forKey: appIdentifier)
		} else {
			activeCountByApp[appIdentifier] = remaining
		}
		appendLocked(entry, for: appIdentifier)
		lock.unlock()
		
		DispatchQueue.main.async {
			NotificationCenter.default.post(name: Self.didUpdateNotification, object: self, userInfo: ["appIdentifier": appIdentifier])
		}
	}
	
	/// Clears buffered terminal output for a single app/package.
	func clear(for appIdentifier: App.Bundle.Identifier) {
		lock.lock()
		entriesByApp.removeValue(forKey: appIdentifier)
		lock.unlock()
		
		DispatchQueue.main.async {
			NotificationCenter.default.post(name: Self.didUpdateNotification, object: self, userInfo: ["appIdentifier": appIdentifier])
		}
	}
	
	private func appendLocked(_ entry: Entry, for appIdentifier: App.Bundle.Identifier) {
		var list = entriesByApp[appIdentifier] ?? []
		list.append(entry)
		if list.count > Self.maxEntriesPerApp {
			list.removeFirst(list.count - Self.maxEntriesPerApp)
		}
		entriesByApp[appIdentifier] = list
	}
	
	/// Strips ANSI escape sequences and collapses bare carriage-return (`\r`) progress updates into readable lines.
	static func sanitizeTerminalOutput(_ raw: String) -> String {
		guard !raw.isEmpty else { return "" }
		var text = raw.replacingOccurrences(of: "\r\n", with: "\n")
		if let regex = ansiRegex {
			let range = NSRange(text.startIndex..<text.endIndex, in: text)
			text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
		}
		// Collapse progress-bar carriage returns within each line (keep the latest non-empty segment)
		if text.contains("\r") {
			let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
				guard line.contains("\r") else { return String(line) }
				let segments = line.split(separator: "\r", omittingEmptySubsequences: true)
				return segments.last.map(String.init) ?? ""
			}
			text = lines.joined(separator: "\n")
		}
		return text
	}
	
	/// Infers a coarse `UpdateOperation.ProgressState` phase from streamed CLI output (Homebrew, npm, uv, Cargo, MacPorts, Nix, mas).
	static func inferProgressState(from outputChunk: String) -> UpdateOperation.ProgressState? {
		let lower = outputChunk.lowercased()
		if lower.contains("installing ") || lower.contains("moving app") || lower.contains("linking ") || lower.contains("upgrading ") || lower.contains("staging ") || lower.contains("installed ") {
			return .installing
		}
		if lower.contains("pouring ") || lower.contains("extracting") || lower.contains("unpacking") || lower.contains("compiling ") || lower.contains("building ") {
			return .extracting(progress: 0)
		}
		if lower.contains("downloading ") || lower.contains("fetching ") || lower.contains("resolving ") || lower.contains("reify") {
			return .downloading(loadedSize: 0, totalSize: 0)
		}
		return nil
	}
}
