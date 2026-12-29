import Foundation
import Security
import CryptoKit
import LocalAuthentication

// Keychain reads made during startup never display authentication UI. Explicit
// unlock and save actions may request authorization from macOS.
enum Vault {
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static var attempted = Set<String>()
    private static let keys = ["qbit-password", "mal-access", "mal-refresh", "github-release-read"]
    private static let localFlag = "credentials.localEncrypted"
    static var usesLocalStorage: Bool { UserDefaults.standard.bool(forKey: localFlag) }
    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cairo/Credentials", isDirectory: true)
    }
    private static var keyFile: URL { folder.appendingPathComponent("device.key") }
    private static var dataFile: URL { folder.appendingPathComponent("vault.bin") }

    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "app.aniflow", kSecAttrAccount as String: key]
    }
    private static func readKeychain(_ key: String, interactive: Bool) throws -> String? {
        var request = query(key)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        if !interactive {
            let context = LAContext()
            context.interactionNotAllowed = true
            request[kSecUseAuthenticationContext as String] = context
        }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw AppError.message("Keychain access was denied or unavailable (\(status)).")
        }
        return value
    }
    private static func writeKeychain(_ key: String, _ value: String) throws {
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(query(key) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(key)
            item.merge(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
                throw AppError.message("Could not save credentials to Keychain.")
            }
        } else if status != errSecSuccess {
            throw AppError.message("Could not update Keychain credentials (\(status)).")
        }
    }
    private static func readLocal() throws -> [String: String] {
        let key = SymmetricKey(data: try Data(contentsOf: keyFile))
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: dataFile))
        let data = try AES.GCM.open(box, using: key)
        return try JSONDecoder().decode([String: String].self, from: data)
    }
    private static func writeLocal(_ values: [String: String], create: Bool) throws {
        let fm = FileManager.default
        if create {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            if !fm.fileExists(atPath: keyFile.path) {
                let key = SymmetricKey(size: .bits256)
                try key.withUnsafeBytes { try Data($0).write(to: keyFile, options: .withoutOverwriting) }
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyFile.path)
            }
        }
        let key = SymmetricKey(data: try Data(contentsOf: keyFile))
        let sealed = try AES.GCM.seal(JSONEncoder().encode(values), using: key)
        guard let combined = sealed.combined else { throw AppError.message("Could not encrypt credentials.") }
        try combined.write(to: dataFile, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dataFile.path)
    }
    static func get(_ key: String) -> String {
        lock.lock(); defer { lock.unlock() }
        if let value = cache[key] { return value }
        guard !attempted.contains(key) else { return "" }
        attempted.insert(key)
        let value: String?
        if usesLocalStorage { value = (try? readLocal())?[key] }
        else { value = try? readKeychain(key, interactive: false) }
        if let value { cache[key] = value }
        return value ?? ""
    }
    static func getAsync(_ key: String) async -> String {
        await Task.detached(priority: .utility) { get(key) }.value
    }
    static func cached(_ key: String) -> String {
        guard lock.try() else { return "" }
        defer { lock.unlock() }
        return cache[key] ?? ""
    }
    static func set(_ key: String, _ value: String) throws {
        lock.lock(); defer { lock.unlock() }
        if usesLocalStorage {
            var values = try readLocal()
            values[key] = value
            try writeLocal(values, create: false)
        } else { try writeKeychain(key, value) }
        cache[key] = value
        attempted.insert(key)
    }
    static func unlockKeychain() throws {
        lock.lock(); defer { lock.unlock() }
        for key in keys {
            if let value = try readKeychain(key, interactive: true) {
                cache[key] = value
                attempted.insert(key)
            }
        }
    }
    // Migration is explicit. Existing Keychain entries are retained as a backup.
    static func setLocalStorage(_ enabled: Bool) throws {
        lock.lock(); defer { lock.unlock() }
        guard enabled != usesLocalStorage else { return }
        if enabled {
            var values: [String: String] = [:]
            for key in keys {
                if let value = cache[key] { values[key] = value }
                else if let value = try readKeychain(key, interactive: true) { values[key] = value }
            }
            try writeLocal(values, create: true)
            cache = values
        } else {
            let values = try readLocal()
            for (key, value) in values { try writeKeychain(key, value) }
            cache = values
        }
        UserDefaults.standard.set(enabled, forKey: localFlag)
        attempted = Set(cache.keys)
        if !enabled {
            // Remove the local copies only after all Keychain writes succeeded.
            try? FileManager.default.removeItem(at: dataFile)
            try? FileManager.default.removeItem(at: keyFile)
        }
    }
}
