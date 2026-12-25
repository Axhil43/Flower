// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation
import Security

/// Secrets (API keys, server token, encryption key) live in the login keychain.
enum FlowbarKeychain {
    private static var service: String {
        (Bundle.main.bundleIdentifier ?? "flower") + ".flowbar"
    }

    /// Where these secrets were before the app was called Boulder.
    private static let oldService = "com.vorssaint.utils.dev.flowbar"

    private static func query(_ account: String, service: String = FlowbarKeychain.service) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func data(_ account: String) -> Data? {
        if let current = read(account, service: service) { return current }
        // macOS asks for the login password here once per secret, because the
        // renamed app counts as a different one. The key to the encrypted notes
        // is always asked for again; nothing else is.
        let asked = "flowbar2.movedSecret.\(account)"
        let isNotesKey = account == "flowbar2.serverCipherKey"
        guard isNotesKey || !UserDefaults.standard.bool(forKey: asked) else { return nil }
        UserDefaults.standard.set(true, forKey: asked)
        guard let old = read(account, service: oldService) else { return nil }
        set(old, for: account)
        return old
    }

    private static func read(_ account: String, service: String) -> Data? {
        var request = query(account, service: service)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    /// True only when there is certainly no such secret, not when access was refused.
    static func isMissing(_ account: String) -> Bool {
        SecItemCopyMatching(query(account) as CFDictionary, nil) == errSecItemNotFound
    }

    @discardableResult
    static func set(_ data: Data, for account: String) -> Bool {
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(query(account) as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var item = query(account)
        item[kSecValueData as String] = data
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func string(_ account: String) -> String {
        data(account).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    @discardableResult
    static func setString(_ value: String, for account: String) -> Bool {
        if value.isEmpty {
            let status = SecItemDelete(query(account) as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        return set(Data(value.utf8), for: account)
    }

    /// Reads a secret, moving it out of preferences if an earlier version left
    /// it there in plain text. The old copy is removed only once it is saved.
    static func migratedString(_ account: String, defaultsKey: String) -> String {
        let defaults = UserDefaults.standard
        let stored = string(account)
        guard let old = defaults.string(forKey: defaultsKey), !old.isEmpty else {
            defaults.removeObject(forKey: defaultsKey)
            return stored
        }
        if !stored.isEmpty {
            defaults.removeObject(forKey: defaultsKey)
            return stored
        }
        if setString(old, for: account) { defaults.removeObject(forKey: defaultsKey) }
        return old
    }
}
