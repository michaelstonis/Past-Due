//
//  UpdateTerminalView.swift
//  Latest
//
//  Copyright © 2026 Past Due. All rights reserved.
//

import Cocoa

/// Docked, vertically resizable terminal console showing live output scoped to the currently selected package/app.
final class UpdateTerminalView: NSView {
	
	var onDragBegan: (() -> Void)?
	var onDragDelta: ((CGFloat) -> Void)?
	var onCloseRequested: (() -> Void)?
	
	private var currentAppIdentifier: App.Bundle.Identifier?
	private var currentAppName: String?
	
	private let topSeparator = NSBox()
	private let headerView = TerminalResizeHeaderView()
	private let terminalIcon = NSImageView()
	private let titleLabel = NSTextField(labelWithString: NSLocalizedString("UpdateTerminalTitle", value: "Update Terminal", comment: "Header title for the docked CLI update terminal pane."))
	private let spinner = NSProgressIndicator()
	private let statusLabel = NSTextField(labelWithString: "")
	private let copyButton = NSButton()
	private let clearButton = NSButton()
	private let closeButton = NSButton()
	private let headerBottomSeparator = NSBox()
	
	private let scrollView = NSScrollView()
	private let textView = NSTextView()
	
	private var renderedAppIdentifier: App.Bundle.Identifier?
	private var renderedEntryCount = 0
	
	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		setupUI()
		observeTerminalLog()
	}
	
	required init?(coder: NSCoder) {
		super.init(coder: coder)
		setupUI()
		observeTerminalLog()
	}
	
	deinit {
		NotificationCenter.default.removeObserver(self)
	}
	
	/// Binds this terminal view to the currently selected app/package so output never carries over across packages.
	func setApp(_ app: App?) {
		let newID = app?.identifier
		let newName = app?.name
		guard newID != currentAppIdentifier || newName != currentAppName else { return }
		currentAppIdentifier = newID
		currentAppName = newName
		renderedEntryCount = 0
		renderedAppIdentifier = nil
		refreshFromLog()
	}
	
	private func setupUI() {
		translatesAutoresizingMaskIntoConstraints = false
		wantsLayer = true
		
		topSeparator.boxType = .separator
		topSeparator.translatesAutoresizingMaskIntoConstraints = false
		addSubview(topSeparator)
		
		headerView.material = .headerView
		headerView.blendingMode = .withinWindow
		headerView.translatesAutoresizingMaskIntoConstraints = false
		headerView.onDragBegan = { [weak self] in self?.onDragBegan?() }
		headerView.onDragDelta = { [weak self] delta in self?.onDragDelta?(delta) }
		addSubview(headerView)
		
		terminalIcon.translatesAutoresizingMaskIntoConstraints = false
		if let symbol = NSImage(systemSymbolName: "terminal.fill", accessibilityDescription: "Terminal") {
			terminalIcon.image = symbol
			terminalIcon.contentTintColor = .secondaryLabelColor
		}
		headerView.addSubview(terminalIcon)
		
		titleLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
		titleLabel.textColor = .labelColor
		titleLabel.lineBreakMode = .byTruncatingTail
		titleLabel.translatesAutoresizingMaskIntoConstraints = false
		headerView.addSubview(titleLabel)
		
		spinner.style = .spinning
		spinner.controlSize = .small
		spinner.isIndeterminate = true
		spinner.isDisplayedWhenStopped = false
		spinner.translatesAutoresizingMaskIntoConstraints = false
		headerView.addSubview(spinner)
		
		statusLabel.font = .systemFont(ofSize: 11, weight: .regular)
		statusLabel.textColor = .secondaryLabelColor
		statusLabel.lineBreakMode = .byTruncatingTail
		statusLabel.translatesAutoresizingMaskIntoConstraints = false
		headerView.addSubview(statusLabel)
		
		configureHeaderIconButton(copyButton, symbol: "doc.on.doc", toolTip: NSLocalizedString("CopyTerminalOutputToolTip", value: "Copy terminal output", comment: "Tooltip for button copying update terminal output."), action: #selector(copyOutput(_:)))
		configureHeaderIconButton(clearButton, symbol: "trash", toolTip: NSLocalizedString("ClearTerminalOutputToolTip", value: "Clear terminal output", comment: "Tooltip for button clearing update terminal output."), action: #selector(clearOutput(_:)))
		configureHeaderIconButton(closeButton, symbol: "chevron.down", toolTip: NSLocalizedString("HideUpdateTerminalToolTip", value: "Hide Update Terminal", comment: "Tooltip for button hiding the docked update terminal."), action: #selector(closeTerminal(_:)))
		
		headerBottomSeparator.boxType = .separator
		headerBottomSeparator.translatesAutoresizingMaskIntoConstraints = false
		headerView.addSubview(headerBottomSeparator)
		
		scrollView.hasVerticalScroller = true
		scrollView.hasHorizontalScroller = false
		scrollView.autohidesScrollers = true
		scrollView.borderType = .noBorder
		scrollView.drawsBackground = true
		scrollView.backgroundColor = Self.terminalBackgroundColor
		scrollView.translatesAutoresizingMaskIntoConstraints = false
		addSubview(scrollView)
		
		textView.isEditable = false
		textView.isSelectable = true
		textView.isRichText = true
		textView.drawsBackground = true
		textView.backgroundColor = Self.terminalBackgroundColor
		textView.textContainerInset = NSSize(width: 10, height: 8)
		textView.isVerticallyResizable = true
		textView.isHorizontallyResizable = false
		textView.autoresizingMask = [.width]
		textView.textContainer?.widthTracksTextView = true
		textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
		textView.font = Self.terminalFont
		scrollView.documentView = textView
		
		NSLayoutConstraint.activate([
			topSeparator.topAnchor.constraint(equalTo: topAnchor),
			topSeparator.leadingAnchor.constraint(equalTo: leadingAnchor),
			topSeparator.trailingAnchor.constraint(equalTo: trailingAnchor),
			
			headerView.topAnchor.constraint(equalTo: topSeparator.bottomAnchor),
			headerView.leadingAnchor.constraint(equalTo: leadingAnchor),
			headerView.trailingAnchor.constraint(equalTo: trailingAnchor),
			headerView.heightAnchor.constraint(equalToConstant: 28),
			
			terminalIcon.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 10),
			terminalIcon.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			terminalIcon.widthAnchor.constraint(equalToConstant: 14),
			terminalIcon.heightAnchor.constraint(equalToConstant: 14),
			
			titleLabel.leadingAnchor.constraint(equalTo: terminalIcon.trailingAnchor, constant: 6),
			titleLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			
			spinner.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
			spinner.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			spinner.widthAnchor.constraint(equalToConstant: 12),
			spinner.heightAnchor.constraint(equalToConstant: 12),
			
			statusLabel.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 5),
			statusLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: copyButton.leadingAnchor, constant: -8),
			
			closeButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -8),
			closeButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			closeButton.widthAnchor.constraint(equalToConstant: 22),
			closeButton.heightAnchor.constraint(equalToConstant: 22),
			
			clearButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -4),
			clearButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			clearButton.widthAnchor.constraint(equalToConstant: 22),
			clearButton.heightAnchor.constraint(equalToConstant: 22),
			
			copyButton.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -4),
			copyButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
			copyButton.widthAnchor.constraint(equalToConstant: 22),
			copyButton.heightAnchor.constraint(equalToConstant: 22),
			
			headerBottomSeparator.bottomAnchor.constraint(equalTo: headerView.bottomAnchor),
			headerBottomSeparator.leadingAnchor.constraint(equalTo: headerView.leadingAnchor),
			headerBottomSeparator.trailingAnchor.constraint(equalTo: headerView.trailingAnchor),
			
			scrollView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
			scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
			scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
			scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
		])
		
		refreshFromLog()
	}
	
	private func configureHeaderIconButton(_ button: NSButton, symbol: String, toolTip: String, action: Selector) {
		button.isBordered = false
		button.bezelStyle = .inline
		button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)
		button.contentTintColor = .secondaryLabelColor
		button.toolTip = toolTip
		button.target = self
		button.action = action
		button.translatesAutoresizingMaskIntoConstraints = false
		headerView.addSubview(button)
	}
	
	private func observeTerminalLog() {
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleLogUpdate(_:)),
			name: UpdateTerminalLog.didUpdateNotification,
			object: UpdateTerminalLog.shared
		)
	}
	
	@objc private func handleLogUpdate(_ notification: Notification) {
		if let updatedID = notification.userInfo?["appIdentifier"] as? App.Bundle.Identifier,
		   updatedID != currentAppIdentifier {
			return
		}
		refreshFromLog()
	}
	
	func refreshFromLog() {
		guard let appID = currentAppIdentifier else {
			titleLabel.stringValue = NSLocalizedString("UpdateTerminalTitle", value: "Update Terminal", comment: "Header title for the docked CLI update terminal pane.")
			spinner.stopAnimation(nil)
			statusLabel.stringValue = ""
			textView.textStorage?.setAttributedString(Self.placeholderAttributedString(for: nil))
			renderedAppIdentifier = nil
			renderedEntryCount = 0
			return
		}
		
		let baseTitle = NSLocalizedString("UpdateTerminalTitle", value: "Update Terminal", comment: "Header title for the docked CLI update terminal pane.")
		if let name = currentAppName {
			titleLabel.stringValue = "\(baseTitle) — \(name)"
		} else {
			titleLabel.stringValue = baseTitle
		}
		
		let log = UpdateTerminalLog.shared
		let entries = log.entries(for: appID)
		let isRunning = log.isRunning(for: appID)
		
		if isRunning {
			spinner.startAnimation(nil)
			statusLabel.stringValue = "Running…"
		} else {
			spinner.stopAnimation(nil)
			statusLabel.stringValue = entries.isEmpty ? "Idle" : "Finished"
		}
		
		let shouldAutoScroll = isScrolledNearBottom()
		
		if entries.isEmpty {
			textView.textStorage?.setAttributedString(Self.placeholderAttributedString(for: currentAppName))
			renderedAppIdentifier = appID
			renderedEntryCount = 0
			return
		}
		
		if renderedAppIdentifier != appID || renderedEntryCount == 0 || renderedEntryCount > entries.count {
			let full = NSMutableAttributedString()
			for entry in entries {
				full.append(Self.attributedString(for: entry))
			}
			textView.textStorage?.setAttributedString(full)
			renderedAppIdentifier = appID
			renderedEntryCount = entries.count
		} else if renderedEntryCount < entries.count {
			if let storage = textView.textStorage {
				storage.beginEditing()
				for index in renderedEntryCount..<entries.count {
					storage.append(Self.attributedString(for: entries[index]))
				}
				storage.endEditing()
			}
			renderedEntryCount = entries.count
		}
		
		if shouldAutoScroll {
			textView.scrollToEndOfDocument(nil)
		}
	}
	
	private func isScrolledNearBottom() -> Bool {
		guard let documentView = scrollView.documentView else { return true }
		let visibleMaxY = scrollView.contentView.bounds.maxY
		let docHeight = documentView.bounds.height
		return docHeight <= scrollView.contentView.bounds.height || (docHeight - visibleMaxY) < 40
	}
	
	// MARK: - Actions
	
	@objc private func copyOutput(_ sender: Any?) {
		guard let appID = currentAppIdentifier else { return }
		let text = UpdateTerminalLog.shared.plainText(for: appID)
		guard !text.isEmpty else { return }
		NSPasteboard.general.clearContents()
		NSPasteboard.general.setString(text, forType: .string)
	}
	
	@objc private func clearOutput(_ sender: Any?) {
		guard let appID = currentAppIdentifier else { return }
		UpdateTerminalLog.shared.clear(for: appID)
	}
	
	@objc private func closeTerminal(_ sender: Any?) {
		onCloseRequested?()
	}
	
	// MARK: - Styling
	
	private static let terminalBackgroundColor = NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.13, alpha: 1.0)
	private static let terminalFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
	private static let terminalBoldFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)
	
	private static func placeholderAttributedString(for appName: String?) -> NSAttributedString {
		let message: String
		if let appName {
			message = "No terminal output for \(appName) yet. Live output will appear here when updating."
		} else {
			message = "Select a package to view its live update terminal output."
		}
		return NSAttributedString(
			string: message,
			attributes: [
				.font: terminalFont,
				.foregroundColor: NSColor(calibratedWhite: 0.50, alpha: 1.0)
			]
		)
	}
	
	private static func attributedString(for entry: UpdateTerminalLog.Entry) -> NSAttributedString {
		let color: NSColor
		let font: NSFont
		switch entry.kind {
		case .command:
			color = NSColor(calibratedRed: 0.45, green: 0.82, blue: 0.99, alpha: 1.0)
			font = terminalBoldFont
		case .output:
			color = NSColor(calibratedWhite: 0.88, alpha: 1.0)
			font = terminalFont
		case .error:
			color = NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.46, alpha: 1.0)
			font = terminalFont
		case .success:
			color = NSColor(calibratedRed: 0.34, green: 0.88, blue: 0.54, alpha: 1.0)
			font = terminalBoldFont
		case .info:
			color = NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.38, alpha: 1.0)
			font = terminalFont
		}
		return NSAttributedString(string: entry.text, attributes: [.font: font, .foregroundColor: color])
	}
}

/// Draggable header bar for vertically resizing the docked Update Terminal pane.
private final class TerminalResizeHeaderView: NSVisualEffectView {
	var onDragBegan: (() -> Void)?
	var onDragDelta: ((CGFloat) -> Void)?
	
	private var dragStartScreenY: CGFloat = 0
	private var isDragging = false
	
	override func resetCursorRects() {
		super.resetCursorRects()
		// Exclude trailing action buttons so they keep the standard arrow cursor
		let resizeRect = NSRect(x: 0, y: 0, width: max(0, bounds.width - 90), height: bounds.height)
		addCursorRect(resizeRect, cursor: .resizeUpDown)
	}
	
	override func draw(_ dirtyRect: NSRect) {
		super.draw(dirtyRect)
		let pillWidth: CGFloat = 28
		let pillHeight: CGFloat = 3
		let pillRect = NSRect(
			x: (bounds.width - pillWidth) / 2.0,
			y: bounds.height - pillHeight - 2.5,
			width: pillWidth,
			height: pillHeight
		)
		let path = NSBezierPath(roundedRect: pillRect, xRadius: 1.5, yRadius: 1.5)
		NSColor.tertiaryLabelColor.withAlphaComponent(0.45).setFill()
		path.fill()
	}
	
	override func mouseDown(with event: NSEvent) {
		let pointInWindow = event.locationInWindow
		dragStartScreenY = window?.convertPoint(toScreen: pointInWindow).y ?? pointInWindow.y
		isDragging = false
		onDragBegan?()
	}
	
	override func mouseDragged(with event: NSEvent) {
		let currentY = window?.convertPoint(toScreen: event.locationInWindow).y ?? event.locationInWindow.y
		let deltaY = currentY - dragStartScreenY
		if !isDragging && abs(deltaY) > 2 {
			isDragging = true
			NSCursor.resizeUpDown.push()
		}
		if isDragging {
			onDragDelta?(deltaY)
		}
	}
	
	override func mouseUp(with event: NSEvent) {
		if isDragging {
			NSCursor.pop()
			isDragging = false
		}
	}
}
