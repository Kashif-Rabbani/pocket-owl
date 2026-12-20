// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OwlCore
import SwiftUI

struct AboutSettingsView: View {
    var body: some View {
        SettingsPage {
            SettingsCard {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pocket Owl").font(.system(size: 17, weight: .semibold))
                        Text("Version \(Self.version)").font(.system(size: 12)).foregroundStyle(.secondary)
                        Text("Private by design: no network, no telemetry, no updates.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            SettingsCard("Licenses") {
                Text(Self.licenses)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    /// Full NOTICE when shipped as a data asset named "NOTICE"; otherwise this summary.
    static var licenses: String {
        if let data = NSDataAsset(name: "NOTICE")?.data, let text = String(data: data, encoding: .utf8) {
            return text
        }
        return """
        Pocket Owl, Copyright (C) 2026 Kashif Rabbani, is licensed under the GNU General Public License, version 3 or later.

        Includes code ported from or derived from:
        • Rectangle: MIT License, Copyright (c) 2019-2026 Ryan Hanson; based on Spectacle, Copyright (c) 2017 Eric Czarny.
        • Stats: MIT License, Copyright (c) 2019 Serhiy Mytrovtsiy.
        • A GPL-3.0-or-later utilities project, named with its copyright holder in NOTICE (Keep Awake, disk card, clipboard behavior).

        Source code for this version: PocketOwl-\(version.split(separator: " ").first ?? "")-source.zip, distributed with the disk image.
        Full notices and license texts: the NOTICE and LICENSE files in the disk image and the source.
        """
    }
}
