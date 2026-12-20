// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import CryptoKit
import OwlCore
import XCTest
@testable import ClipboardKit

/// Temp dir, throwaway defaults suite and a fixed key. Never the real Keychain, defaults or pasteboard.
@MainActor
class ClipboardTestCase: XCTestCase {
    var tempDir: URL!
    var suiteName: String!
    var defaults: UserDefaults!
    var settings: ClipboardSettings!
    let key = SymmetricKey(size: .bits256)
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("pocketowl-clip-\(UUID().uuidString)")
        suiteName = "pocketowl.test.clipboard.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        settings = ClipboardSettings(settings: Settings(defaults: defaults))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempDir)
        defaults.removePersistentDomain(forName: suiteName)
    }

    var secure: SecureStore { SecureStore(provider: StaticKeyProvider(key: key)) }
    var storeDir: URL { tempDir.appendingPathComponent("Clipboard") }

    func makeStore() throws -> ClipboardStore {
        try ClipboardStore(directory: storeDir, secure: secure, settings: settings, calendar: calendar) { [unowned self] in
            self.clock
        }
    }

    func pngData(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        return rep.representation(using: .png, properties: [:])!
    }
}
