import SwiftUI

struct HabitEditorView: View {
    let request: HabitEditorRequest

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HabitDraft
    @State private var nameTouched = false
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    init(request: HabitEditorRequest) {
        self.request = request
        _draft = State(initialValue: request.draft)
    }

    private var isNew: Bool { request.habit == nil }
    private var issues: [HabitDraft.Issue] { draft.validate() }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.m) {
                SymbolTile(symbol: draft.symbolName, tint: draft.color.color, size: 34)
                Text(isNew ? String(localized: "New Habit") : String(localized: "Edit Habit")).font(.dsTitle)
                Spacer()
            }
            .padding(DS.Spacing.l)
            .animation(.snappy, value: draft.color)

            Divider()

            Form {
                Section {
                    TextField("Name", text: $draft.name, prompt: Text("e.g. Read 20 minutes"))
                        .focused($nameFocused)
                        .onChange(of: draft.name) { _, _ in nameTouched = true }
                    if nameTouched {
                        IssueList(issues: issues.filter { $0 == .emptyName || $0 == .nameTooLong })
                    }
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                        ForEach(HabitDraft.symbolOptions, id: \.self) { symbol in
                            let isSelected = symbol == draft.symbolName
                            Button { draft.symbolName = symbol } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 32, height: 32)
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? draft.color.color : Color.dsSubtleFill))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(symbol.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(of: ".", with: " "))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, DS.Spacing.xxs)
                }
                Section("Color") {
                    HStack(spacing: DS.Spacing.s) {
                        ForEach(HabitColor.allCases) { color in
                            Button { draft.color = color } label: {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(draft.color == color ? 0.6 : 0), lineWidth: 2).padding(-3))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(color.title)
                            .accessibilityAddTraits(draft.color == color ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, DS.Spacing.xxs)
                }
                Section("Goal") {
                    Stepper(value: $draft.targetCount, in: HabitDraft.targetRange) {
                        Text("\(draft.targetCount) per day").monospacedDigit()
                    }
                    TextField("Unit", text: $draft.unit, prompt: Text(draft.targetCount == 1 ? String(localized: "time") : String(localized: "times, glasses, pages…")))
                    LabeledContent("Days") { WeekdayPicker(selection: $draft.weekdays) }
                    IssueList(issues: issues.filter { $0 == .noDays || $0 == .invalidTarget })
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if !isNew { Button("Delete…", role: .destructive) { confirmDelete = true } }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? String(localized: "Add Habit") : String(localized: "Save")) {
                    app.saveHabit(draft, editing: request.habit)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.app(.primary))
                .disabled(!issues.isEmpty)
            }
            .buttonStyle(.app())
            .padding(DS.Spacing.l)
        }
        .frame(minWidth: 500, idealWidth: 520, minHeight: 600, idealHeight: 640)
        .onAppear { if isNew { nameFocused = true } }
        .confirmationDialog("Delete “\(request.draft.name)”?", isPresented: $confirmDelete) {
            Button("Delete Habit", role: .destructive) {
                if let habit = request.habit { app.deleteHabit(habit) }
                dismiss()
            }
        } message: {
            Text("This removes the habit and its entire history.")
        }
    }
}

#Preview {
    HabitEditorView(request: HabitEditorRequest(habit: nil, draft: HabitDraft()))
        .previewEnvironment()
}
