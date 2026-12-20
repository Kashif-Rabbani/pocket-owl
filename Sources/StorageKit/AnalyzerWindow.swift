// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore
import SwiftUI

@MainActor
final class AnalyzerModel: ObservableObject {
    enum Phase: Equatable { case idle, scanning, done, failed(String) }

    @Published var phase: Phase = .idle
    @Published var progress: ScanProgress?
    @Published var result: ScanResult?
    @Published var selection: Set<String> = []
    @Published var notice: String?

    private let home: URL
    private var task: Task<Void, Never>?
    private let log = Log.make("storage")

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    func start() {
        task?.cancel()
        phase = .scanning
        progress = nil
        selection = []
        notice = nil
        let home = self.home
        task = Task { [weak self] in
            do {
                let tree = try await Scanner().scan(home: home) { p in
                    Task { @MainActor in self?.progress = p }
                }
                let result = await Task.detached { Classifier.classify(tree) }.value
                guard let self, !Task.isCancelled else { return }
                self.result = result
                self.phase = .done
                self.log.info("Scan done: \(result.safe.count, privacy: .private) safe, \(result.yourCall.count, privacy: .private) your call")
            } catch is CancellationError {
                // cancel() already reset the phase.
            } catch {
                self?.phase = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        phase = result == nil ? .idle : .done
    }

    func isSelectable(_ f: Finding) -> Bool { !TrashGuard.isProtected(f.path) }

    func reveal(_ f: Finding) {
        guard let result else { return }
        NSWorkspace.shared.activateFileViewerSelecting([result.url(for: f.path)])
    }

    func trashSelected() {
        guard let result else { return }
        var seen = Set<String>()
        let items = (result.safe + result.yourCall + result.biggest).filter {
            selection.contains($0.path) && seen.insert($0.path).inserted
        }
        let out = Trasher().run(items, in: result)
        if out.cancelled { return }
        self.result = result.removing(Set(out.trashed))
        selection.subtract(out.trashed)
        var parts = ["Moved \(out.trashed.count) item\(out.trashed.count == 1 ? "" : "s") to the Trash."]
        if !out.rejected.isEmpty { parts.append("\(out.rejected.count) skipped (protected, changed or missing).") }
        if !out.failed.isEmpty { parts.append("\(out.failed.count) failed.") }
        notice = parts.joined(separator: " ")
    }

    func copyPrompt() {
        guard let result else { return }
        let text = PromptBuilder.build(disk: DiskCapacity.read(), result: result)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        notice = "Prompt copied. Paste it into Claude or another assistant."
    }
}

struct AnalyzerView: View {
    @ObservedObject var model: AnalyzerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.phase {
            case .idle:
                idle
            case .scanning:
                scanning
            case .failed(let message):
                Text("Scan failed: \(message)").foregroundStyle(.red)
                Button("Try again") { model.start() }
            case .done:
                if let result = model.result { results(result) }
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 480, alignment: .topLeading)
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Find what uses space in your home folder")
                .font(.title3.weight(.semibold))
            Text("The scan runs on this Mac only and can take a few minutes. Nothing is deleted unless you select items and confirm.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Scan home folder") { model.start() }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var scanning: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Scanning…").font(.headline)
                Spacer()
                Button("Cancel") { model.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
            if let p = model.progress {
                Text(p.currentFolder)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
                Text("\(Bytes.format(p.bytesSoFar)) in \(p.foldersScanned) folders so far")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func results(_ r: ScanResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your home folder uses \(Bytes.format(r.totalBytes)).")
                .font(.headline)
            if r.unreadable > 0 {
                Label("\(r.unreadable) folders unreadable; grant Full Disk Access for full results.",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
            List {
                group("Safe to clear: build output and caches that rebuild themselves (about \(Bytes.format(r.safeBytes)))", r.safe)
                group("Big, but your call (about \(Bytes.format(r.yourCallBytes)))", r.yourCall)
                group("Biggest folders", r.biggest)
            }
            .listStyle(.inset)
            if let notice = model.notice {
                Text(notice).foregroundStyle(.secondary)
            }
            HStack {
                Button("Move to Trash…") { model.trashSelected() }
                    .disabled(model.selection.isEmpty)
                Button("Copy prompt for Claude") { model.copyPrompt() }
                    .help("Copies a summary with sizes and ~ paths. Nothing is sent.")
                Spacer()
                Button("Scan again") { model.start() }
            }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [Finding]) -> some View {
        Section(title) {
            if items.isEmpty {
                Text("Nothing found").foregroundStyle(.secondary)
            }
            ForEach(items) { f in row(f) }
        }
    }

    private func row(_ f: Finding) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Toggle("", isOn: Binding(
                get: { model.selection.contains(f.path) },
                set: { on in
                    if on { model.selection.insert(f.path) } else { model.selection.remove(f.path) }
                }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(!model.isSelectable(f))
                .help(model.isSelectable(f) ? "Select" : "Protected folder: open it in Finder instead")
            VStack(alignment: .leading, spacing: 2) {
                Text(f.title).fontWeight(.medium)
                Text(f.explanation.isEmpty ? f.displayPath : "\(f.displayPath): \(f.explanation)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.leading, CGFloat(f.level) * 14)
            Spacer()
            Text(Bytes.format(f.bytes)).monospacedDigit()
            Button { model.reveal(f) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless)
                .help("Show in Finder")
                .accessibilityLabel("Show \(f.title) in Finder")
        }
    }
}

@MainActor
final class AnalyzerWindowController {
    let model = AnalyzerModel()

    private lazy var window: NSWindow = {
        let w = NSWindow(contentViewController: NSHostingController(rootView: AnalyzerView(model: model)))
        w.title = "Storage Analyzer"
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        w.setContentSize(NSSize(width: 680, height: 620))
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }()

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
