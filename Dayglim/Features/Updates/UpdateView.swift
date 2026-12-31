import SwiftUI

/// The update popup: what's new, then it's installed. If that can't be, the disk image is downloaded, with how to finish.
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
        VStack(spacing: DS.Spacing.xl) {
            VStack(spacing: DS.Spacing.s) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 84, height: 84)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            if case .ready = phase { installSteps } else { notes }
            if case .failed(let message) = phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.dsWarningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .padding(.horizontal, 28)
        .padding(.top, DS.Spacing.s)
        .padding(.bottom, DS.Spacing.xl)
        .frame(width: 400)
        // The title bar is transparent, so the background runs up behind it.
        .background { Color.dsCanvas.ignoresSafeArea() }
    }

    private var title: String {
        if case .ready = phase { return String(localized: "Ready to install") }
        return String(localized: "Update available")
    }

    private var subtitle: String {
        if case .ready(let url) = phase { return String(localized: "“\(url.lastPathComponent)” is in your Downloads folder.") }
        return String(localized: "Dayglim \(version) is out. You have \(Bundle.main.shortVersion).")
    }

    @ViewBuilder private var notes: some View {
        let lines = ReleaseNotes.lines(release.notes ?? "")
        if !lines.isEmpty {
            ScrollView { noteLines(lines) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 220)
                // As tall as the notes, up to 220, and never squeezed.
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.dsCardControl.opacity(0.85)))
        }
    }

    private func noteLines(_ lines: [ReleaseNotes.Line]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line {
                case .heading(let text):
                    Text(inline(text)).font(.system(size: 13, weight: .semibold))
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.dsLink)
                            .accessibilityHidden(true)
                        Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                    }
                case .text(let text):
                    Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.l)
    }

    private var installSteps: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            step(1, String(localized: "Click Quit and Install. Dayglim closes and the disk image opens."))
            step(2, String(localized: "Drag Dayglim onto Applications and choose Replace."))
            step(3, String(localized: "Open Dayglim. If macOS blocks it, go to System Settings → Privacy & Security and click Open Anyway."))
            Text("Your reminders, habits, history and settings are kept.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.dsCardControl.opacity(0.85)))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.dsOnMain)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.dsMain))
            Text(text)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        VStack(spacing: DS.Spacing.s) {
            switch phase {
            case .prompt, .failed:
                Button(phase == .prompt ? String(localized: "Update Now") : String(localized: "Try Again")) { download() }
                    .buttonStyle(.app(.primary, fillsWidth: true))
                    .keyboardShortcut(.defaultAction)
                HStack(spacing: DS.Spacing.s) {
                    Button("Skip This Version") { app.skipUpdate(release) }
                        .buttonStyle(.app(fillsWidth: true))
                    Button("Remind Me Later") { app.closeUpdateWindow() }
                        .buttonStyle(.app(fillsWidth: true))
                        .keyboardShortcut(.cancelAction)
                }
            case .downloading:
                HStack(spacing: DS.Spacing.s) {
                    ProgressView().controlSize(.small)
                    Text("Updating…").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
                // As tall as the buttons it replaces, so the window doesn't jump.
                .frame(height: 80)
            case .ready(let url):
                Button("Quit and Install") { app.quitAndInstall(url) }
                    .buttonStyle(.app(.primary, fillsWidth: true))
                    .keyboardShortcut(.defaultAction)
                HStack(spacing: DS.Spacing.s) {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .buttonStyle(.app(fillsWidth: true))
                    Button("Later") { app.closeUpdateWindow() }
                        .buttonStyle(.app(fillsWidth: true))
                        .keyboardShortcut(.cancelAction)
                }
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
            if await app.installUpdate(asset, version: version) { return }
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
