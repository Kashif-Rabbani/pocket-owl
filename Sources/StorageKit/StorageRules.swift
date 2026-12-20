// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum StorageCategory: String, Sendable {
    case safe
    case yourCall
}

/// One analyzer rule. Paths are home-relative ("Library/Caches"), never absolute.
public struct StorageRule: Sendable {
    public enum Match: Sendable, Equatable {
        /// Exactly this home-relative path.
        case path(String)
        /// Each direct child of this home-relative folder (one finding per child).
        case childrenOf(String)
        /// Any folder with this name found during the walk (not directly in home),
        /// optionally only when the parent folder holds one of the given files.
        case named(String, besideAnyOf: [String])
        /// A git worktree: a folder whose `.git` is a file.
        case gitWorktree
        /// A project: a folder with a `.git` directory.
        case gitRepo
    }

    public var id: String
    public var title: String
    public var match: Match
    public var category: StorageCategory
    public var explanation: String
    /// Findings smaller than this are not shown.
    public var minBytes: Int64

    public init(id: String, title: String, match: Match, category: StorageCategory,
                explanation: String, minBytes: Int64) {
        self.id = id
        self.title = title
        self.match = match
        self.category = category
        self.explanation = explanation
        self.minBytes = minBytes
    }
}

public enum StorageRules {
    static let mb: Int64 = 1_000_000
    static let gb: Int64 = 1_000_000_000

    /// Folder names the scanner remembers wherever it sees them (see `.named`).
    public static let patternNames: Set<String> = [
        "node_modules", "DerivedData", ".gradle", "build", "Pods", "target", ".venv",
    ]
    /// Files the scanner notes in each folder, for `.named(_, besideAnyOf:)`.
    public static let markerFiles: Set<String> = ["build.gradle", "build.gradle.kts", "Cargo.toml"]

    public static let all: [StorageRule] = safe + yourCall

    static let safe: [StorageRule] = [
        rule("xcode-derived", "Xcode DerivedData", .path("Library/Developer/Xcode/DerivedData"), .safe,
             "Xcode build output. Rebuilt on the next build.", 10 * mb),
        rule("ios-device-support", "iOS DeviceSupport", .path("Library/Developer/Xcode/iOS DeviceSupport"), .safe,
             "Debug symbols for iPhones you plugged in. Xcode copies them again when needed.", 10 * mb),
        rule("simulator-caches", "Simulator caches", .path("Library/Developer/CoreSimulator/Caches"), .safe,
             "Simulator runtime caches. Recreated automatically.", 10 * mb),
        rule("homebrew-cache", "Homebrew cache", .path("Library/Caches/Homebrew"), .safe,
             "Downloaded Homebrew bottles. Same as `brew cleanup -s`.", 10 * mb),
        rule("yarn-cache", "Yarn cache", .path("Library/Caches/Yarn"), .safe,
             "Yarn package cache. Downloaded again when needed.", 10 * mb),
        rule("cocoapods-cache", "CocoaPods cache", .path("Library/Caches/CocoaPods"), .safe,
             "CocoaPods download cache. Downloaded again when needed.", 10 * mb),
        rule("pip-cache", "pip cache", .path("Library/Caches/pip"), .safe,
             "Python package cache. Downloaded again when needed.", 10 * mb),
        rule("npm-cache", "npm cache", .path(".npm/_cacache"), .safe,
             "npm package cache. Same as `npm cache clean --force`.", 10 * mb),
        rule("pnpm-store", "pnpm store", .path("Library/pnpm/store"), .safe,
             "pnpm package store. Same as `pnpm store prune`; packages download again.", 10 * mb),
        rule("gradle-caches", "Gradle caches", .path(".gradle/caches"), .safe,
             "Gradle dependency cache. The next Android build is slower while it downloads.", 10 * mb),
        rule("dot-cache", "~/.cache", .path(".cache"), .safe,
             "Tool caches (many CLI tools). Recreated when needed.", 10 * mb),
        rule("app-cache", "App cache", .childrenOf("Library/Caches"), .safe,
             "Cache files the app recreates. Quit the app first.", 50 * mb),
        rule("project-derived", "Project DerivedData", .named("DerivedData", besideAnyOf: []), .safe,
             "Xcode build output inside a project. Rebuilt on the next build.", 10 * mb),
        rule("gradle-build", "Gradle build folder", .named("build", besideAnyOf: ["build.gradle", "build.gradle.kts"]), .safe,
             "Gradle build output. Same as `./gradlew clean`.", 10 * mb),
        rule("project-gradle", "Project .gradle folder", .named(".gradle", besideAnyOf: []), .safe,
             "Per-project Gradle cache. Recreated on the next build.", 10 * mb),
        rule("cargo-target", "Cargo target folder", .named("target", besideAnyOf: ["Cargo.toml"]), .safe,
             "Rust build output. Same as `cargo clean`.", 10 * mb),
    ]

    static let yourCall: [StorageRule] = [
        rule("git-worktree", "Git worktree", .gitWorktree, .yourCall,
             "Extra checkout of a repo. It can hold uncommitted changes: commit or push them, then `git worktree remove` it.",
             10 * mb),
        rule("xcode-archives", "Xcode Archives", .path("Library/Developer/Xcode/Archives"), .yourCall,
             "Old app builds you archived. Keep the latest; delete the rest in Xcode Organizer.", 100 * mb),
        rule("simulator-devices", "iOS Simulators", .path("Library/Developer/CoreSimulator/Devices"), .yourCall,
             "Simulator devices and their app data. Remove unused ones in Xcode, Devices and Simulators.", 100 * mb),
        rule("android-avd", "Android emulators", .path(".android/avd"), .yourCall,
             "Android emulator images. Delete unused ones in Android Studio Device Manager.", 100 * mb),
        rule("android-sdk", "Android SDK", .path("Library/Android/sdk"), .yourCall,
             "Android SDK platforms and system images. Remove old ones in the SDK Manager.", 100 * mb),
        rule("docker-desktop", "Docker Desktop data", .path("Library/Containers/com.docker.docker"), .yourCall,
             "Docker images, containers and volumes. Prune them from Docker Desktop.", 100 * mb),
        rule("docker", "~/.docker", .path(".docker"), .yourCall,
             "Docker CLI data and contexts.", 100 * mb),
        rule("claude-projects", "Claude session history", .path(".claude/projects"), .yourCall,
             "Old Claude Code transcripts. Deleting them loses your past sessions.", 100 * mb),
        rule("downloads", "Downloads", .path("Downloads"), .yourCall,
             "Files you downloaded. Sort by size in Finder and remove what you no longer need.", gb),
        rule("movies", "Movies", .path("Movies"), .yourCall,
             "Video files. Check for old exports and screen recordings.", gb),
        rule("app-support", "App data", .childrenOf("Library/Application Support"), .yourCall,
             "App data, settings and caches. Deleting it may reset or sign you out of the app.", gb),
        rule("containers", "Sandboxed app data", .childrenOf("Library/Containers"), .yourCall,
             "A sandboxed app's data. Deleting it resets the app.", gb),
        rule("node-modules", "node_modules", .named("node_modules", besideAnyOf: []), .yourCall,
             "JavaScript dependencies. `npm install` brings them back.", 100 * mb),
        rule("pods", "Pods", .named("Pods", besideAnyOf: []), .yourCall,
             "CocoaPods dependencies. `pod install` brings them back.", 100 * mb),
        rule("venv", "Python .venv", .named(".venv", besideAnyOf: []), .yourCall,
             "Python virtual environment. Recreate it from requirements.", 100 * mb),
        rule("large-project", "Large project", .gitRepo, .yourCall,
             "A big project folder (size without items listed above). Trashing it moves the whole folder, source code included.", gb),
    ]

    private static func rule(_ id: String, _ title: String, _ match: StorageRule.Match, _ category: StorageCategory,
                             _ explanation: String, _ minBytes: Int64) -> StorageRule {
        StorageRule(id: id, title: title, match: match, category: category, explanation: explanation, minBytes: minBytes)
    }
}
