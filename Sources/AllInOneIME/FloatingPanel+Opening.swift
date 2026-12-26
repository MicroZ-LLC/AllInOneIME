import AllInOneIMECore

extension FloatingPanel {
    func openReminderSettings() { sources.openReminderSettings() }

    func click(_ action: () -> Void) {
        guard swipedRow == nil else {
            closeSwipe()
            return
        }
        action()
    }

    func openReminders() { sources.openReminders() }

    func open(_ task: AgentTaskRow) {
        if task.progress.isAnsweredInTerminal { openInTerminal(task) } else { sources.openAgent(task.id) }
    }

    func openInTerminal(_ task: AgentTaskRow) { sources.openAgentInTerminal(task.id) }
}
