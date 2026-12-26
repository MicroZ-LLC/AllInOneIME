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
        if task.goesBack { closeDropDown() }
    }

    func openInTerminal(_ task: AgentTaskRow) {
        closeSwipe()
        sources.openAgentInTerminal(task.id)
    }
}
