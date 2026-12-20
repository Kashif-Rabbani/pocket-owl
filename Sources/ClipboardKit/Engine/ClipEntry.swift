// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum ClipKind: String, Codable, CaseIterable, Sendable {
    case text, link, image, file, color

    /// "Text", "Link", ... (Information pane "Content type").
    public var displayName: String {
        switch self {
        case .text: "Text"
        case .link: "Link"
        case .image: "Image"
        case .file: "File"
        case .color: "Color"
        }
    }

    /// SF Symbol for compact rows.
    public var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .file: "doc"
        case .color: "paintpalette"
        }
    }
}

public struct ClipEntry: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var kind: ClipKind
    /// Text, link or color source. Nil for images and files.
    public var text: String?
    /// `file://` URL strings, for `.file`.
    public var fileURLs: [String]
    /// Sealed image blob, for `.image`.
    public var blobID: UUID?
    public var sourceBundleID: String?
    public var sourceName: String?
    public var copiedAt: Date
    public var pinned: Bool
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var byteCount: Int
    public var charCount: Int
    /// SHA-256 hex of kind + content; used for dedupe.
    public var contentHash: String

    public init(id: UUID = UUID(), kind: ClipKind, text: String? = nil, fileURLs: [String] = [], blobID: UUID? = nil,
                sourceBundleID: String? = nil, sourceName: String? = nil, copiedAt: Date = Date(), pinned: Bool = false,
                pixelWidth: Int? = nil, pixelHeight: Int? = nil, byteCount: Int = 0, charCount: Int = 0,
                contentHash: String = "") {
        self.id = id
        self.kind = kind
        self.text = text
        self.fileURLs = fileURLs
        self.blobID = blobID
        self.sourceBundleID = sourceBundleID
        self.sourceName = sourceName
        self.copiedAt = copiedAt
        self.pinned = pinned
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.byteCount = byteCount
        self.charCount = charCount
        self.contentHash = contentHash
    }

    /// File URLs as `URL`s (only well-formed file URLs).
    public var files: [URL] {
        fileURLs.compactMap { URL(string: $0) }.filter(\.isFileURL)
    }

    /// One-line list title: "Image (1015×707)", the file name, or the first text line.
    public var title: String {
        switch kind {
        case .image:
            if let w = pixelWidth, let h = pixelHeight { return "Image (\(w)×\(h))" }
            return "Image"
        case .file:
            let names = files.map(\.lastPathComponent)
            if names.count == 1 { return names[0] }
            return names.isEmpty ? "File" : "\(names.count) Files"
        case .text, .link, .color:
            // Only looks at the first 200 visible characters, so huge entries stay cheap per row and keystroke.
            let start = (text ?? "").drop(while: \.isWhitespace)
            let firstLine = start.prefix(200).prefix { !$0.isNewline }
            return String(firstLine).trimmingCharacters(in: .whitespaces)
        }
    }

    /// Case-insensitive match on title, full text, file paths and source app name.
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        if let text { if text.localizedCaseInsensitiveContains(q) { return true } } // title is a prefix of text
        else if title.localizedCaseInsensitiveContains(q) { return true }
        if files.contains(where: { $0.path.localizedCaseInsensitiveContains(q) }) { return true }
        if let sourceName, sourceName.localizedCaseInsensitiveContains(q) { return true }
        return false
    }
}
