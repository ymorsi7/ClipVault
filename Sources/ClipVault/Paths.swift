import Foundation

enum Paths {
    /// Hidden application-support directory (not in plain Documents).
    static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(".ClipVault", isDirectory: true)
    }

    /// Encrypted permanent archive — survives Clear. Mode 0600.
    static var vaultFile: URL {
        supportDir.appendingPathComponent(".vault.dat")
    }

    /// Encrypted ring of the visible top-100 history.
    static var historyFile: URL {
        supportDir.appendingPathComponent(".history.dat")
    }

    /// Salt + KDF metadata (no secrets).
    static var metaFile: URL {
        supportDir.appendingPathComponent(".meta.json")
    }

    static func ensureDirectories() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try fm.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: supportDir.path
        )
    }
}
