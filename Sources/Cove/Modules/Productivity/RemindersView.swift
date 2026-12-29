import SwiftUI

struct RemindersView: View {
    @Bindable var planner: Planner
    let book: Notebook
    let accent: Color
    let done: () -> Void

    private var apple: Bool { planner.useApple }
    private var draft: Binding<String> { apple ? $planner.appleDraft : $planner.localDraft }
    private var includeTime: Bool { apple && planner.includeTime }

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                mode("On My Mac", system: false)
                mode("Apple Reminders", system: true)
                Spacer()
                if apple, planner.access[.reminders] == .connected {
                    Button { Task { await planner.refresh(.reminders) } } label: {
                        Image(systemName: "arrow.clockwise").frame(width: 24, height: 24)
                    }.help("Refresh Apple Reminders")
                } else if !apple {
                    Text("\(book.items.filter { !$0.completed }.count) open")
                        .foregroundStyle(.secondary)
                }
            }
            if apple && planner.access[.reminders] != .connected {
                Spacer(minLength: 0)
                ConnectPlanner(planner: planner, module: .reminders, accent: accent)
                Spacer(minLength: 0)
            } else {
                composer
                if let issue = apple ? planner.error[.reminders] : book.problem {
                    Text(issue).foregroundStyle(.orange)
                }
                if apple ? planner.tasks.isEmpty : book.items.isEmpty {
                    Spacer()
                    Text(apple ? "No open reminders" : "Your checklist is empty")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            if apple {
                                ForEach(planner.tasks) { item in appleRow(item) }
                            } else {
                                ForEach(book.items) { item in localRow(item) }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 7).padding(.bottom, 14)
        .buttonStyle(.plain).foregroundStyle(.white).tint(accent).font(.system(size: 12))
        .onAppear { book.load() }
        .onDisappear { book.save() }
        .watching(planner, .reminders, enabled: apple)
    }

    private func mode(_ label: String, system: Bool) -> some View {
        Button { done(); planner.useApple = system } label: {
            Text(label).fontWeight(.medium).padding(.horizontal, 11).frame(height: 25)
                .foregroundStyle(apple == system ? accent : .white.opacity(0.65))
                .background(apple == system ? accent.opacity(0.14) : .white.opacity(0.07), in: Capsule())
        }
        .accessibilityAddTraits(apple == system ? .isSelected : [])
    }

    private var composer: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                TextField(apple ? "Add to Apple Reminders" : "New checklist item", text: draft)
                    .textFieldStyle(.plain).font(.system(size: 13)).onSubmit { submit() }
                if apple {
                    Button {
                        planner.includeTime.toggle()
                        if planner.due < Date.now { planner.due = Date.now.addingTimeInterval(3600) }
                    } label: {
                        Image(systemName: includeTime ? "bell.fill" : "bell")
                            .foregroundStyle(includeTime ? accent : .white.opacity(0.7))
                            .frame(width: 26, height: 26)
                    }
                    .help(includeTime ? "Remove alert" : "Set a due date and alert")
                }
                Button { submit() } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(accent)
                }
                .accessibilityLabel("Add item").disabled(!valid).opacity(valid ? 1 : 0.4)
            }
            .padding(.horizontal, 11).frame(height: 38)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))

            if includeTime {
                DatePicker("Due and alert", selection: $planner.due,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.field)
                    .controlSize(.small)
                if !futureTime { Text("Choose a future time.").foregroundStyle(.orange) }
            }
        }
        .disabled(apple ? planner.saving : !book.editable)
    }

    private var futureTime: Bool {
        (EventKitSource.dueComponents(for: planner.due).date ?? .distantPast) > Date.now
    }

    private var valid: Bool {
        !draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (!includeTime || futureTime)
    }

    private func submit() {
        guard valid else { return }
        if !apple {
            if book.add(planner.localDraft) { planner.localDraft = "" }
            return
        }
        let title = planner.appleDraft
        let due = includeTime ? planner.due : nil
        Task {
            if await planner.create(title: title, due: due) {
                planner.appleDraft = ""
                planner.includeTime = false
            }
        }
    }

    private func localRow(_ item: ChecklistItem) -> some View {
        HStack {
            Button { book.toggle(item) } label: {
                HStack(spacing: 10) {
                    Image(systemName: item.completed ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17)).foregroundStyle(item.completed ? accent : .white.opacity(0.65))
                    Text(item.title).strikethrough(item.completed).lineLimit(2)
                        .font(.system(size: 13)).opacity(item.completed ? 0.55 : 1)
                    Spacer(minLength: 0)
                }.frame(minHeight: 32).contentShape(Rectangle())
            }
            Button { book.remove(item) } label: {
                Image(systemName: "xmark").frame(width: 24, height: 24).foregroundStyle(.secondary)
            }
            .help("Remove from local checklist")
        }
        .padding(.horizontal, 5)
    }

    private func appleRow(_ item: AppleTask) -> some View {
        HStack(spacing: 10) {
            Button { Task { await planner.complete(item) } } label: {
                Image(systemName: item.writable ? "circle" : "lock")
                    .font(.system(size: 17)).foregroundStyle(accent).frame(width: 25, height: 30)
            }
            .disabled(!item.writable || planner.saving)
            .accessibilityLabel("Complete \(item.title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 13, weight: .medium))
                Text(item.list).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let due = item.due {
                let overdue = item.timed ? due < Date.now : due < Calendar.current.startOfDay(for: .now)
                Text(due.formatted(date: .abbreviated, time: item.timed ? .shortened : .omitted))
                    .foregroundStyle(overdue ? .orange : .white.opacity(0.7))
                    .font(.caption)
            }
        }
        .lineLimit(1).frame(height: 40).help(item.title)
    }
}
