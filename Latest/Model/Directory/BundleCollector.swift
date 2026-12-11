//
//  BundleCollector.swift
//  Latest
//
//  Created by Max Langer on 07.03.24.
//  Copyright © 2024 Max Langer. All rights reserved.
//

import Foundation
import UniformTypeIdentifiers

/// Gathers apps at a given URL.
enum BundleCollector {
	
	/// Excluded subfolders that won't be checked.
	private static let excludedSubfolders = Set<String>()
	
	/// Set of bundles that should not be included in Latest.
	private static let excludedBundleIdentifiers = Set([
		// Safari Web Apps
		"com.apple.Safari.WebApp"
	])
	
	private static let appExtension = UTType.applicationBundle.preferredFilenameExtension
	
	/// Returns a list of application bundles at the given URL.
	static func collectBundles(at url: URL) -> [App.Bundle] {
		let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
		
		var bundles = [App.Bundle]()
		while let bundleURL = enumerator?.nextObject() as? URL {
			guard !excludedSubfolders.contains(where: { bundleURL.path.contains($0) }) else {
				enumerator?.skipDescendants()
				continue
			}
			
			if bundleURL.pathExtension == appExtension, let bundle = bundle(forAppAt: bundleURL) {
				bundles.append(bundle)
			}
		}

		return bundles
	}
	
	
	// MARK: - Utilities
		
	/// Returns a bundle representation for the app at the given url, without Spotlight Metadata.
	static func bundle(forAppAt url: URL) -> App.Bundle? {
		guard let appBundle = Bundle(url: url),
			  let identifier = appBundle.bundleIdentifier else {
			return nil
		}
		
		let buildNumber = appBundle.uncachedBundleVersion
		let versionNumber = appBundle.versionNumber
		let appName = appBundle.bundleName ?? url.deletingPathExtension().lastPathComponent
		
		// Find update source
		guard let source = UpdateCheckCoordinator.source(forAppAt: url) else {
			return nil
		}
		
		// Skip bundles which are explicitly excluded
		guard !excludedBundleIdentifiers.contains(where: { identifier.contains($0) }) else {
			return nil
		}
		
		// Build version. Skip bundle if neither short version nor build number is provided.
		let version = Version(
			versionNumber: versionNumber.flatMap { VersionParser.parse(versionNumber: $0) },
			buildNumber: buildNumber.flatMap { VersionParser.parse(buildNumber: $0) }
		)
		guard !version.isEmpty else {
			return nil
		}
		
		// Create bundle
		return App.Bundle(version: version, name: appName, bundleIdentifier: identifier, fileURL: url, source: source)
	}

}

fileprivate extension Bundle {
	
	/// Returns the bundle version which is guaranteed to be current.
	var uncachedBundleVersion: String? {
		let bundleRef = CFBundleCreate(.none, self.bundleURL as CFURL)
		
		// (NS)Bundle has a cache for (all?) properties, presumably to reduce disk access. Therefore, after updating an app, the old bundle version may be
		// returned. Flushing the cache (private method) resolves this.
		_CFBundleFlushBundleCaches(bundleRef)
		
		return infoDictionary?["CFBundleVersion"] as? String
	}
	
	/// Returns the bundle name when working without Spotlight.
	var bundleName: String? {
		if let name = infoDictionary?["CFBundleName"] as? String, !name.isEmpty {
			return name
		}
		if let displayName = infoDictionary?["CFBundleDisplayName"] as? String, !displayName.isEmpty {
			return displayName
		}
		return nil
	}
	
	/// Returns the short version string when working without Spotlight.
	/// For Code-OSS / Electron derivative apps (such as Positron) that store the engine version in
	/// `CFBundleShortVersionString` and the actual application version in `Contents/Resources/app/product.json`,
	/// prefers the product-specific version key when present.
	var versionNumber: String? {
		let plistVersion = infoDictionary?["CFBundleShortVersionString"] as? String
		if let productVersion = resolveElectronProductVersion(plistVersion: plistVersion) {
			return productVersion
		}
		return plistVersion
	}
	
	private func resolveElectronProductVersion(plistVersion: String?) -> String? {
		let productJSONURL = bundleURL.appendingPathComponent("Contents/Resources/app/product.json", isDirectory: false)
		guard let data = try? Data(contentsOf: productJSONURL),
			  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
			return nil
		}
		
		// Check for `<appName>Version` (e.g. `positronVersion` in Positron IDE) when `CFBundleShortVersionString`
		// matches the underlying Code-OSS `"version"` key.
		if let appName = bundleName?.lowercased().filter({ $0.isLetter || $0.isNumber }), !appName.isEmpty,
		   let specificVersion = json["\(appName)Version"] as? String, !specificVersion.isEmpty {
			if let buildNumber = json["\(appName)BuildNumber"] as? String, !buildNumber.isEmpty, !specificVersion.contains(buildNumber) {
				return "\(specificVersion)-\(buildNumber)"
			}
			return specificVersion
		}
		
		return nil
	}
}
