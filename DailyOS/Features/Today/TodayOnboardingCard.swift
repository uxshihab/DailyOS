import SwiftUI

/// Shown when there are no reminders yet.
struct TodayOnboardingCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Welcome to DailyOS").font(.dsTitle)
                Text("Gentle reminders for water, movement, meals, rest and focus. Start with a recommended set or build your own.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button { app.addRecommendedReminders() } label: {
                    Label("Add Recommended Reminders", systemImage: "sparkles")
                }
                .buttonStyle(.app(.primary))
                Button("Create Your Own") { app.newReminder() }.buttonStyle(.app())
            }
            Divider()
            Text("Or look at ideas for one thing").font(.dsCaption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: DS.Spacing.m)], spacing: DS.Spacing.m) {
                ForEach(Friend.allCases) { friend in
                    Button { app.selection = .friend(friend) } label: {
                        HStack(spacing: DS.Spacing.m) {
                            FriendTile(friend: friend)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(friend.title).font(.dsHeadline)
                                Text("\(friend.ideas.count) ideas").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(DS.Spacing.s)
                        .hoverHighlight()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle(padding: DS.Spacing.xl)
    }
}
