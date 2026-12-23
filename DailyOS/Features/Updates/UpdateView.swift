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
        .environment(\.isOnGlow, true)
        // The title bar is transparent, so the background runs up behind it.
        .background { GlowBackground(colors: .brand).ignoresSafeArea() }
    }

    private var title: String {
        if case .ready = phase { return String(localized: "Ready to install") }
        return String(localized: "Update available")
    }

    private var subtitle: String {
        if case .ready(let url) = phase { return String(localized: "“\(url.lastPathComponent)” is in your Downloads folder.") }
        return String(localized: "DailyOS \(version) is out. You have \(Bundle.main.shortVersion).")
    }

    @ViewBuilder private var notes: some View {
        let lines = ReleaseNotes.lines(release.notes ?? "")
        if !lines.isEmpty {
            ScrollView { noteLines(lines) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 220)
                // As tall as the notes, up to 220, and never squeezed.
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.dsGlowControl.opacity(0.85)))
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
                            .foregroundStyle(Color.dsBrand)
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
            step(1, String(localized: "Click Quit and Install. DailyOS closes and the disk image opens."))
            step(2, String(localized: "Drag DailyOS onto Applications and choose Replace."))
            step(3, String(localized: "Open DailyOS. If macOS blocks it, go to System Settings → Privacy & Security and click Open Anyway."))
            Text("Your reminders, habits, history and settings are kept.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.dsGlowControl.opacity(0.85)))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.dsOnBrand)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.dsBrand))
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
                Button(phase == .prompt ? String(localized: "Download Update") : String(localized: "Try Again")) { download() }
                    .buttonStyle(.popup(.primary, fillsWidth: true, height: 38))
                    .keyboardShortcut(.defaultAction)
                HStack(spacing: DS.Spacing.s) {
                    Button("Skip This Version") { app.skipUpdate(release) }
                        .buttonStyle(.popup(.quiet, fillsWidth: true))
                    Button("Remind Me Later") { app.closeUpdateWindow() }
                        .buttonStyle(.popup(.quiet, fillsWidth: true))
                        .keyboardShortcut(.cancelAction)
                }
            case .downloading:
                HStack(spacing: DS.Spacing.s) {
                    ProgressView().controlSize(.small)
                    Text("Downloading…").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
                // As tall as the buttons it replaces, so the window doesn't jump.
                .frame(height: 78)
            case .ready(let url):
                Button("Quit and Install") { app.quitAndInstall(url) }
                    .buttonStyle(.popup(.primary, fillsWidth: true, height: 38))
                    .keyboardShortcut(.defaultAction)
                HStack(spacing: DS.Spacing.s) {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .buttonStyle(.popup(.quiet, fillsWidth: true))
                    Button("Later") { app.closeUpdateWindow() }
                        .buttonStyle(.popup(.quiet, fillsWidth: true))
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
