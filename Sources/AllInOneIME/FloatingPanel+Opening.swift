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
        sources.openAgent(task)
        if task.askedIn != nil { closeDropDown() }
    }

    func openInTerminal(_ task: AgentTaskRow) {
        closeSwipe()
        sources.openAgentInTerminal(task.id)
    }
}
