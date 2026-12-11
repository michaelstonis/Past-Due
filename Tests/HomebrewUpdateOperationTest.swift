//
//  HomebrewUpdateOperationTest.swift
//  LatestTests
//

import XCTest
@testable import Latest

final class HomebrewUpdateOperationTest: XCTestCase {
	
	private func caskroom(with tokens: [String]) throws -> URL {
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("Caskroom-\(UUID().uuidString)")
		for token in tokens {
			try FileManager.default.createDirectory(at: url.appendingPathComponent(token), withIntermediateDirectories: true)
		}
		addTeardownBlock { try? FileManager.default.removeItem(at: url) }
		return url
	}
	
	func testRecognizesCasksThatHomebrewManages() throws {
		let caskroom = try caskroom(with: ["firefox", "powershell@preview"])
		XCTAssertTrue(HomebrewUpdateOperation.isInstalled(caskToken: "firefox", in: [caskroom]))
		XCTAssertTrue(HomebrewUpdateOperation.isInstalled(caskToken: "powershell@preview", in: [caskroom]))
		XCTAssertFalse(HomebrewUpdateOperation.isInstalled(caskToken: "zoom", in: [caskroom]), "Not installed through Homebrew")
	}
	
	func testChecksEveryCaskroom() throws {
		let first = try caskroom(with: [])
		let second = try caskroom(with: ["firefox"])
		XCTAssertTrue(HomebrewUpdateOperation.isInstalled(caskToken: "firefox", in: [first, second]))
	}
	
	func testBuildsTheUpgradeCommand() {
		XCTAssertEqual(HomebrewUpdateOperation.upgradeArguments(forCaskToken: "firefox"), ["upgrade", "--cask", "--greedy", "firefox"])
	}
	
	func testRejectsTokensThatCouldBeTakenForOptionsOrPaths() throws {
		for token in ["", "--force", "-x", "../firefox", "a/b", "fire fox", "a;b", "Firefox"] {
			XCTAssertFalse(HomebrewUpdateOperation.isValid(caskToken: token), "\(token) must not be passed to brew")
			XCTAssertNil(HomebrewUpdateOperation.upgradeArguments(forCaskToken: token))
		}
		let caskroom = try caskroom(with: ["firefox"])
		XCTAssertFalse(HomebrewUpdateOperation.isInstalled(caskToken: "../Caskroom/firefox", in: [caskroom]))
	}
	
	func testPackageManagerUpdatesAreQueuedOneAtATime() {
		final class FakeSerialPackageOperation: UpdateOperation, @unchecked Sendable {
			override var requiresSerialExecution: Bool { true }
			let label: String
			let onStart: (String) -> Void
			let onFinish: (String) -> Void
			
			init(label: String, onStart: @escaping (String) -> Void, onFinish: @escaping (String) -> Void) {
				self.label = label
				self.onStart = onStart
				self.onFinish = onFinish
				let bundleID = "test.pkg.\(label)"
				let appID = App.Bundle(
					version: Version(versionNumber: "1.0", buildNumber: nil),
					name: label,
					bundleIdentifier: bundleID,
					fileURL: URL(fileURLWithPath: "/tmp/\(label)"),
					source: .homebrew
				).identifier
				super.init(bundleIdentifier: bundleID, appIdentifier: appID)
			}
			
			override func execute() {
				super.execute()
				onStart(label)
				Thread.sleep(forTimeInterval: 0.05)
				onFinish(label)
				finish()
			}
		}
		
		// Verify HomebrewUpdateOperation itself opts into serial execution across all package managers
		let brewOp = HomebrewUpdateOperation(
			bundleIdentifier: "sh.brew.formula.jq",
			appIdentifier: App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "jq", bundleIdentifier: "sh.brew.formula.jq", fileURL: URL(fileURLWithPath: "/opt/homebrew/Cellar/jq"), source: .homebrew).identifier,
			caskToken: "jq",
			packageKind: .formula
		)
		let npmOp = HomebrewUpdateOperation(
			bundleIdentifier: "com.npmjs.global.typescript",
			appIdentifier: App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "typescript", bundleIdentifier: "com.npmjs.global.typescript", fileURL: URL(fileURLWithPath: "/opt/homebrew/lib/node_modules/typescript"), source: .homebrew).identifier,
			caskToken: "npm:typescript",
			packageKind: .npmGlobal
		)
		XCTAssertTrue(brewOp.requiresSerialExecution)
		XCTAssertTrue(npmOp.requiresSerialExecution)
		
		let queue = UpdateQueue()
		let lock = NSLock()
		var activeCount = 0
		var maxObservedConcurrency = 0
		var events: [String] = []
		let allDone = expectation(description: "All serial package operations finished")
		allDone.expectedFulfillmentCount = 3
		
		for name in ["brew-jq", "npm-ts", "uv-ruff"] {
			let op = FakeSerialPackageOperation(
				label: name,
				onStart: { label in
					lock.lock()
					activeCount += 1
					maxObservedConcurrency = max(maxObservedConcurrency, activeCount)
					events.append("start:\(label)")
					lock.unlock()
				},
				onFinish: { label in
					lock.lock()
					activeCount -= 1
					events.append("end:\(label)")
					lock.unlock()
					allDone.fulfill()
				}
			)
			queue.addOperation(op)
		}
		
		wait(for: [allDone], timeout: 5.0)
		XCTAssertEqual(maxObservedConcurrency, 1, "Package manager updates must run strictly one at a time")
		XCTAssertEqual(events, [
			"start:brew-jq", "end:brew-jq",
			"start:npm-ts", "end:npm-ts",
			"start:uv-ruff", "end:uv-ruff"
		])
	}
	
}
