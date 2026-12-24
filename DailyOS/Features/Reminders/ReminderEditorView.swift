import SwiftUI
import AppKit

/// Create / edit sheet for a reminder. Works on a `ReminderDraft` and only writes on Save.
struct ReminderEditorView: View {
    let request: ReminderEditorRequest

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.soundVolume) private var volume = 0.7
    @State private var draft: ReminderDraft
    @State private var titleTouched = false
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    init(request: ReminderEditorRequest) {
        self.request = request
        _draft = State(initialValue: request.draft)
    }

    private var isNew: Bool { request.reminder == nil }

    private var issues: [ReminderDraft.Issue] {
        draft.validate(checkPastDate: isNew || draft.schedule != request.draft.schedule)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            Form {
                detailsSection
                categorySection
                scheduleSection
                alertSection
            }
            .formStyle(.grouped)
            Divider()
            footer
        }
        .frame(minWidth: 560, idealWidth: 580, minHeight: 640, idealHeight: 720)
        .onAppear { if isNew { titleFocused = true } }
        .confirmationDialog("Delete “\(request.draft.title)”?", isPresented: $confirmDelete) {
            Button("Delete Reminder", role: .destructive) {
                if let reminder = request.reminder { app.deleteReminder(reminder) }
                dismiss()
            }
        } message: {
            Text("It won't remind you again. Past activity stays in Insights.")
        }
    }

    // MARK: Header & footer

    private var header: some View {
        HStack(spacing: DS.Spacing.m) {
            CategoryIcon(category: draft.category, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(isNew ? String(localized: "New Reminder") : String(localized: "Edit Reminder")).font(.dsTitle)
                Text(draft.schedule.summary()).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(DS.Spacing.l)
        .animation(.snappy, value: draft.category)
    }

    private var footer: some View {
        HStack {
            if !isNew {
                Button("Delete…", role: .destructive) { confirmDelete = true }
            }
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isNew ? String(localized: "Add Reminder") : String(localized: "Save")) { save() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!issues.isEmpty)
        }
        .padding(DS.Spacing.l)
    }

    // MARK: Sections

    private var detailsSection: some View {
        Section {
            TextField("Title", text: $draft.title, prompt: Text("e.g. Drink a glass of water"))
                .focused($titleFocused)
                .onChange(of: draft.title) { _, _ in titleTouched = true }
            TextField("Notes", text: $draft.notes, prompt: Text("Shown when it pops up (optional)"), axis: .vertical)
                .lineLimit(2...4)
            if titleTouched {
                IssueList(issues: draft.issues(for: .title, in: issues))
            }
        }
    }

    private var categorySection: some View {
        Section("Category") {
            CategoryPickerGrid(selection: $draft.category)
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Text("Suggestions").font(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Spacing.s) {
                        ForEach(draft.category.templates) { template in
                            Button {
                                withAnimation(.snappy) {
                                    draft.apply(template)
                                    titleTouched = true
                                }
                            } label: {
                                Text(template.title)
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(draft.category.color.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                            .help(template.schedule.summary())
                        }
                    }
                }
            }
        }
    }

    private var scheduleSection: some View {
        Section("Schedule") {
            Picker("Repeat", selection: $draft.schedule.kind) {
                ForEach(RepeatKind.allCases) { Text($0.title).tag($0) }
            }

            switch draft.schedule.kind {
            case .once:
                DatePicker("Date", selection: $draft.schedule.startDate, displayedComponents: .date)
                DatePicker("Time", selection: timeBinding(\.minuteOfDay), displayedComponents: .hourAndMinute)
            case .daily, .weekdays, .weekends, .custom:
                DatePicker("Time", selection: timeBinding(\.minuteOfDay), displayedComponents: .hourAndMinute)
                if draft.schedule.kind == .custom {
                    LabeledContent("Days") { WeekdayPicker(selection: $draft.schedule.customWeekdays) }
                }
                DatePicker("Starts", selection: $draft.schedule.startDate, displayedComponents: .date)
            case .interval:
                Picker("Every", selection: $draft.schedule.intervalMinutes) {
                    ForEach(ReminderSchedule.intervalOptions, id: \.self) { minutes in
                        Text(Formatters.duration(minutes: minutes)).tag(minutes)
                    }
                }
                DatePicker("From", selection: timeBinding(\.windowStartMinutes), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: timeBinding(\.windowEndMinutes), displayedComponents: .hourAndMinute)
                LabeledContent("Days") { WeekdayPicker(selection: $draft.schedule.customWeekdays) }
                DatePicker("Starts", selection: $draft.schedule.startDate, displayedComponents: .date)
                if draft.schedule.occurrencesPerDay > 0 {
                    Text("\(draft.schedule.occurrencesPerDay) reminders per active day")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            IssueList(issues: draft.issues(for: .schedule, in: issues))
            QuietHoursNote(schedule: draft.schedule)
        }
    }

    private var alertSection: some View {
        Section("Alert") {
            Toggle("Enabled", isOn: $draft.isEnabled)
            Picker("Snooze for", selection: $draft.snoozeMinutes) {
                ForEach(snoozeChoices, id: \.self) { Text(Formatters.duration(minutes: $0)).tag($0) }
            }
            HStack {
                Picker("Sound", selection: $draft.sound) {
                    ForEach(ReminderSound.allCases) { Text($0.title).tag($0) }
                }
                Button { SoundService.shared.play(draft.sound, volume: volume) } label: {
                    Image(systemName: "play.circle")
                }
                .buttonStyle(.icon)
                .disabled(draft.sound == .none)
                .help("Preview sound")
                .accessibilityLabel("Preview sound")
            }
            Picker("Animation", selection: $draft.alertAnimation) {
                ForEach(AlertAnimation.allCases) { Text($0.title).tag($0) }
            }
            Text(draft.alertAnimation.detail).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var snoozeChoices: [Int] {
        let options = ReminderDraft.snoozeOptions
        return options.contains(draft.snoozeMinutes) ? options : (options + [draft.snoozeMinutes]).sorted()
    }

    // MARK: Helpers

    private func timeBinding(_ keyPath: WritableKeyPath<ReminderSchedule, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(on: Date(), minuteOfDay: draft.schedule[keyPath: keyPath]) ?? Date() },
            set: { draft.schedule[keyPath: keyPath] = Calendar.current.minuteOfDay(for: $0) }
        )
    }

    private func save() {
        guard issues.isEmpty else {
            titleTouched = true
            NSSound.beep()
            return
        }
        app.saveReminder(draft, editing: request.reminder)
        dismiss()
    }
}

/// Inline validation messages.
struct IssueList<Issue: Identifiable>: View {
    let issues: [Issue]
    var message: (Issue) -> String

    var body: some View {
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(issues) { issue in
                    Label(message(issue), systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .transition(.opacity)
        }
    }
}

extension IssueList where Issue == ReminderDraft.Issue {
    init(issues: [ReminderDraft.Issue]) {
        self.init(issues: issues, message: \.message)
    }
}

extension IssueList where Issue == HabitDraft.Issue {
    init(issues: [HabitDraft.Issue]) {
        self.init(issues: issues, message: \.message)
    }
}

struct CategoryPickerGrid: View {
    @Binding var selection: ReminderCategory

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.s), count: 4), spacing: DS.Spacing.s) {
            ForEach(ReminderCategory.allCases) { category in
                let isSelected = category == selection
                Button { withAnimation(.snappy) { selection = category } } label: {
                    VStack(spacing: DS.Spacing.xs) {
                        CategoryIcon(category: category, size: 28)
                        Text(category.title)
                            .font(.system(size: 11, weight: .medium))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .foregroundStyle(isSelected ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .padding(DS.Spacing.xs)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                            .fill(isSelected ? category.color.opacity(0.12) : Color.dsSubtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                            .strokeBorder(isSelected ? category.color : .clear, lineWidth: 1.5)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(category.summary)
                .accessibilityLabel(category.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, DS.Spacing.xxs)
    }
}

#Preview {
    ReminderEditorView(request: ReminderEditorRequest(reminder: nil, draft: ReminderDraft(category: .hydration)))
        .previewEnvironment()
}
