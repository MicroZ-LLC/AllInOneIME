import AllInOneIMECore

extension FloatingPanel {
    func openReminderSettings() { sources.openReminderSettings() }

    func openReminders() { sources.openReminders() }

    func open(_ task: AgentTaskRow) { sources.openAgent(task.id) }
}
