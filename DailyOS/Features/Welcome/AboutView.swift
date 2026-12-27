import SwiftUI

/// DailyOS → About DailyOS.
struct AboutView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("DailyOS")
                    .font(.title.weight(.semibold))
                Text("Version \(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Text("Gentle reminders and habits for water, movement, eye breaks, meals and rest.")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Label("No account, no analytics, no tracking.", systemImage: "lock.shield")
                Label("Your data stays on this Mac, backed up daily.", systemImage: "externaldrive")
                Label("Made with SwiftUI and SwiftData.", systemImage: "swift")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.m)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            HStack {
                Button("Welcome Tour") {
                    app.aboutWindow?.close()
                    app.showWelcome()
                }
                Button("Backup & Export…") {
                    app.aboutWindow?.close()
                    app.showMainWindow(selecting: .settings)
                }
            }
            .buttonStyle(.app())

            Text("© 2026 DailyOS. Not a medical device: DailyOS doesn't diagnose or treat any condition.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DS.Spacing.xxl)
        .padding(.top, 36)
        .padding(.bottom, DS.Spacing.xl)
        .frame(width: 380)
    }
}
