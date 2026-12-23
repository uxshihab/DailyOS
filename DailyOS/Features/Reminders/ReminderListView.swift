import SwiftUI
import SwiftData

/// Manage reminders: all of them, or one category with its templates.
struct ReminderListView: View {
    let category: ReminderCategory?

    @Environment(AppModel.self) private var app
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @State private var search = ""
    @State private var pendingDelete: Reminder?

    private var filtered: [Reminder] {
        reminders
            .filter { category == nil || $0.category == category }
            .filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) }
            .sorted { ($0.schedule.firstMinuteOfDay, $0.title) < ($1.schedule.firstMinuteOfDay, $1.title) }
    }

    var body: some View {
        let items = filtered
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                header(count: items.count)
                if let category { templatesCard(category) }
                remindersCard(items)
            }
            .pageLayout()
        }
        .navigationTitle(category?.title ?? String(localized: "All Reminders"))
        .searchable(text: $search, placement: .toolbar, prompt: "Search reminders")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { app.newReminder(category: category) } label: { Label("New Reminder", systemImage: "plus") }
            }
        }
        .confirmationDialog("Delete “\(pendingDelete?.title ?? "")”?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { reminder in
            Button("Delete Reminder", role: .destructive) { app.deleteReminder(reminder) }
        } message: { _ in
            Text("It won't remind you again. Past activity stays in Insights.")
        }
    }

    @ViewBuilder
    private func header(count: Int) -> some View {
        if let category {
            HStack(alignment: .center, spacing: DS.Spacing.l) {
                CategoryIcon(category: category, size: 52)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(category.title).font(.dsLargeTitle)
                    Text(category.summary).foregroundStyle(.secondary)
                }
                Spacer()
                Button { app.newReminder(category: category) } label: { Label("Add Reminder", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        } else {
            PageHeader(title: String(localized: "All Reminders"),
                       subtitle: String(localized: "\(reminders.count) reminders · \(reminders.filter(\.isEnabled).count) active")) {
                Button { app.newReminder() } label: { Label("Add Reminder", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }

    private func templatesCard(_ category: ReminderCategory) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(title: String(localized: "Templates"), subtitle: String(localized: "Start from a suggestion and adjust it to fit your day."))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: DS.Spacing.m)], spacing: DS.Spacing.m) {
                ForEach(category.templates) { template in
                    Button { app.newReminder(template: template) } label: {
                        HStack(alignment: .top, spacing: DS.Spacing.m) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(template.title).font(.dsHeadline)
                                Text(template.schedule.summary()).font(.caption).foregroundStyle(.secondary)
                                Text(template.notes).font(.caption).foregroundStyle(.tertiary).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(category.color)
                        }
                        .padding(DS.Spacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous).fill(Color.dsSubtleFill))
                        .hoverHighlight()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
    }

    private func remindersCard(_ items: [Reminder]) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            SectionHeader(title: String(localized: "Reminders"), subtitle: items.isEmpty ? nil : String(localized: "\(items.count) total"))
            if items.isEmpty {
                InlineEmptyState(symbol: search.isEmpty ? "bell.badge" : "magnifyingglass",
                                 title: search.isEmpty ? String(localized: "No reminders yet") : String(localized: "No matches"),
                                 message: search.isEmpty ? String(localized: "Add one, or start from a template.") : String(localized: "Try a different search."))
            } else {
                ForEach(items) { reminder in
                    ReminderRow(reminder: reminder, onDelete: { pendingDelete = reminder })
                    if reminder.id != items.last?.id { Divider().padding(.leading, 52) }
                }
            }
        }
        .cardStyle()
    }
}

struct ReminderRow: View {
    let reminder: Reminder
    var onDelete: () -> Void

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            CategoryIcon(category: reminder.category, size: 32)
                .saturation(reminder.isEnabled ? 1 : 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title).font(.dsHeadline)
                    .foregroundStyle(reminder.isEnabled ? .primary : .secondary)
                HStack(spacing: 6) {
                    Text(reminder.schedule.summary())
                    if reminder.sound != .none {
                        Image(systemName: "speaker.wave.2.fill").help("Sound: \(reminder.sound.title)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: DS.Spacing.s)
            Toggle("Enabled", isOn: Binding(get: { reminder.isEnabled },
                                            set: { app.setEnabled($0, for: reminder) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .help(reminder.isEnabled ? String(localized: "Disable reminder") : String(localized: "Enable reminder"))
            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More actions")
            .accessibilityLabel("More actions for \(reminder.title)")
        }
        .padding(.vertical, DS.Spacing.xs)
        .padding(.horizontal, DS.Spacing.xs)
        .hoverHighlight()
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { app.edit(reminder) }
        .contextMenu { menuItems }
        .accessibilityAction(named: "Edit Reminder") { app.edit(reminder) }
    }

    @ViewBuilder private var menuItems: some View {
        Button("Edit…", systemImage: "pencil") { app.edit(reminder) }
        Button("Duplicate", systemImage: "plus.square.on.square") { app.duplicate(reminder) }
        Button(reminder.isEnabled ? String(localized: "Disable") : String(localized: "Enable"), systemImage: reminder.isEnabled ? "bell.slash" : "bell") {
            app.setEnabled(!reminder.isEnabled, for: reminder)
        }
        Divider()
        Button("Delete…", systemImage: "trash", role: .destructive) { onDelete() }
    }
}

#Preview("Category") {
    ReminderListView(category: .hydration)
        .previewEnvironment()
        .frame(width: 900, height: 700)
}
