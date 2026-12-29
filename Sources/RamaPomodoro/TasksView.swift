import SwiftUI

struct TasksView: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var newTitle = ""
    @State private var editingID: String?
    @State private var editTitle = ""

    var body: some View {
        let p = store.palette
        let tasks = store.data.tasks
        let active = tasks.filter { !$0.completed }
        let done = tasks.filter { $0.completed }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tasks").appFont(20, .semibold).foregroundStyle(p.text)

                Card(title: "Add new task") {
                    HStack(spacing: 8) {
                        TextField("What are you working on?", text: $newTitle)
                            .textFieldStyle(.plain)
                            .appFont(13)
                            .foregroundStyle(p.text)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 10).fill(p.inputBg)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1)))
                            .onSubmit(add)
                        Button("Add", action: add)
                            .pomodoroStyle(p, .primary)
                            .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                            .opacity(newTitle.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                    }
                }

                if !active.isEmpty {
                    Card(title: "Active tasks (\(active.count))") {
                        VStack(spacing: 6) { ForEach(active) { row($0, completed: false) } }
                    }
                }

                if !done.isEmpty {
                    Card(title: "Completed (\(done.count))") {
                        VStack(spacing: 6) { ForEach(done) { row($0, completed: true) } }
                    }
                }

                if tasks.isEmpty {
                    Text("No tasks yet. Add one above to start tracking your work.")
                        .appFont(12).foregroundStyle(p.muted)
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 8)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func add() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        store.addTask(t)
        newTitle = ""
    }

    private func row(_ task: TaskItem, completed: Bool) -> some View {
        let p = store.palette
        let selected = !completed && store.currentTask == task.title
        return VStack(alignment: .leading, spacing: 6) {
            if editingID == task.id {
                TextField("Task", text: $editTitle)
                    .textFieldStyle(.plain)
                    .appFont(13).foregroundStyle(p.text)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 10).fill(p.inputBg)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1)))
                    .onSubmit { saveEdit(task) }
                HStack(spacing: 6) {
                    Button("Save") { saveEdit(task) }.pomodoroStyle(p, small: true)
                    Button("Cancel") { editingID = nil }.pomodoroStyle(p, small: true)
                }
            } else {
                HStack(spacing: 8) {
                    Button { store.toggleTask(id: task.id) } label: {
                        Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 17))
                            .foregroundStyle(completed ? p.accent : p.muted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(completed ? "Mark as incomplete" : "Mark as complete")

                    Text(task.title)
                        .appFont(13)
                        .strikethrough(completed)
                        .foregroundStyle(completed ? p.muted : p.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(2)

                    if !completed && !selected {
                        Button("Focus") { store.setTask(task.title) }
                            .pomodoroStyle(p, small: true).help("Select for focus session")
                    }
                    iconButton("pencil", help: "Edit task") { editingID = task.id; editTitle = task.title }
                    iconButton("trash", help: "Delete task", danger: true) { store.deleteTask(id: task.id) }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? p.accent.opacity(0.14) : p.surface)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? p.accent.opacity(0.6) : p.border, lineWidth: 1)))
    }

    private func iconButton(_ name: String, help: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        let p = store.palette
        return Button(action: action) {
            Image(systemName: name).font(.system(size: 12))
                .foregroundStyle(danger ? p.danger : p.muted)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func saveEdit(_ task: TaskItem) {
        let t = editTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if store.currentTask == task.title { store.setTask(t) }     // keep the selected task in step
        store.updateTask(id: task.id, title: t)
        editingID = nil
    }
}
