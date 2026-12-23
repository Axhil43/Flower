// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Brings settings along from the time this app was built as "Vorssaint
/// (Developer)". macOS files both by bundle identifier, so the renamed app would
/// otherwise start from nothing. The old copies are left as they are.
enum FlowerMigration {
    private static let oldIdentifier = "com.vorssaint.utils.dev"
    private static let doneKey = "flower.settingsMoved"

    /// Runs before anything reads the settings.
    static func runOnce() {
        guard let identifier = Bundle.main.bundleIdentifier, identifier != oldIdentifier else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)

        let current = defaults.persistentDomain(forName: identifier) ?? [:]
        for (key, value) in defaults.persistentDomain(forName: oldIdentifier) ?? [:] where current[key] == nil {
            defaults.set(value, forKey: key)
        }

        let manager = FileManager.default
        guard let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let old = support.appendingPathComponent(oldIdentifier, isDirectory: true)
        let new = support.appendingPathComponent(identifier, isDirectory: true)
        if manager.fileExists(atPath: old.path), !manager.fileExists(atPath: new.path) {
            try? manager.copyItem(at: old, to: new)
        }
    }
}
