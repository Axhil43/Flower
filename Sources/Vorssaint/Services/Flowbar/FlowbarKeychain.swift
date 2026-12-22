// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation
import Security

/// Secrets (API keys, server token, encryption key) live in the login keychain.
enum FlowbarKeychain {
    private static var service: String {
        (Bundle.main.bundleIdentifier ?? "flower") + ".flowbar"
    }

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func data(_ account: String) -> Data? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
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
