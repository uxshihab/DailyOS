import SwiftUI

/// The update popup: what's new, then download, then how to finish.
struct UpdateView: View {
    enum Phase: Equatable {
        case prompt, downloading, ready(URL), failed(String)
    }

    @Environment(AppModel.self) private var app
    let release: ReleaseInfo
    @State private var phase: Phase

    init(release: ReleaseInfo, phase: Phase = .prompt) {
        self.release = release
        _phase = State(initialValue: phase)
    }

    /// As published: "1.2.0", where `AppVersion` would shorten it to "1.2".
    private var version: String {
        release.tag.lowercased().hasPrefix("v") ? String(release.tag.dropFirst()) : release.tag
    }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.l) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.weight(.semibold))
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                switch phase {
                case .ready: installSteps
                default: notes
                }
                if case .failed(let message) = phase {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                buttons
            }
        }
        .padding(DS.Spacing.xl)
        .frame(width: 520)
    }

    private var title: String {
        if case .ready = phase { return "DailyOS \(version) is ready to install" }
        return "A new version of DailyOS is available"
    }

    private var subtitle: String {
        if case .ready(let url) = phase { return "“\(url.lastPathComponent)” is in your Downloads folder." }
        return "DailyOS \(version) is available. You have \(Bundle.main.shortVersion)."
    }

    @ViewBuilder private var notes: some View {
        let lines = ReleaseNotes.lines(release.notes ?? "")
        if !lines.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        switch line {
                        case .heading(let text):
                            Text(inline(text)).font(.dsHeadline)
                        case .bullet(let text):
                            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                                Text("•").accessibilityHidden(true)
                                Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                            }
                        case .text(let text):
                            Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DS.Spacing.m)
            }
            .frame(height: 170)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
        }
    }

    private var installSteps: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            step(1, "Click Quit and Install. DailyOS closes and the disk image opens.")
            step(2, "Drag DailyOS onto Applications and choose Replace.")
            step(3, "Open DailyOS. If macOS blocks it, go to System Settings → Privacy & Security and click Open Anyway.")
            Text("Your reminders, habits, history and settings are kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            Text("\(number).").monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var buttons: some View {
        HStack {
            switch phase {
            case .prompt, .failed:
                Button("Skip This Version") { app.skipUpdate(release) }
                Spacer()
                Button("Remind Me Later") { app.closeUpdateWindow() }
                    .keyboardShortcut(.cancelAction)
                Button(phase == .prompt ? "Download Update" : "Try Again") { download() }
                    .keyboardShortcut(.defaultAction)
            case .downloading:
                ProgressView().controlSize(.small)
                Text("Downloading…").foregroundStyle(.secondary)
                Spacer()
            case .ready(let url):
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Spacer()
                Button("Later") { app.closeUpdateWindow() }
                    .keyboardShortcut(.cancelAction)
                Button("Quit and Install") { app.quitAndInstall(url) }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func download() {
        guard let asset = release.diskImage else {
            // No disk image attached: the release page is the next best place.
            if release.pageURL.scheme == "https" { NSWorkspace.shared.open(release.pageURL) }
            app.closeUpdateWindow()
            return
        }
        phase = .downloading
        Task {
            do {
                phase = .ready(try await UpdateService.download(asset, version: version))
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}
