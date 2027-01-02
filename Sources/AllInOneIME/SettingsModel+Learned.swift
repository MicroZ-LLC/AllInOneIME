import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    var learnedCount: Int { learned.count + selectionOffApps.count + min(lettersAsTyped, 1) }

    func refreshLearned() {
        learned = LearnedShared.store.items(appName: { AppNames.name(for: $0) }, chinese: config.typedChinese)
        selectionOffApps = LearnedShared.store.selectionOffApps
        let week = WeekStatsShared.store.stats.snapshot(for: .current)
        weekStatsKept = WeekStatsShared.store.stats.hasCommands || week.firstRecordedDay != nil
    }

    func forgetWeekStats() {
        weekStatsKept = false
        WeekStatsShared.store.forgetAll()
    }

    func forget(_ item: LearnedItem) {
        LearnedShared.store.forget(item)
        refreshLearned()
    }

    func forgetSelectionOff(_ app: String) {
        LearnedShared.store.forgetSelectionOff(in: app)
        refreshLearned()
    }

    func forgetAllLearned() {
        LearnedShared.store.forgetAll()
        forgetWeekStats()
        refreshLearned()
        weekStatsKept = false; SharedKeptResults.store.clear()
    }

    func clearRecentQuestions() {
        QuestionHistoryStore.clear()
        recentQuestions = 0
        if persists { ICloudSyncController.shared.questionsCleared() }
    }

    func forgetQuestions() {
        if ownsQuestions { QuestionHistoryStore.forget() } else { QuestionHistoryStore.clear() }
        refreshRecentQuestions()
    }

    func refreshRecentQuestions() {
        recentQuestions = QuestionHistoryStore.history.entries.count
        if forgettingQuestions != QuestionHistoryStore.deleting { forgettingQuestions = QuestionHistoryStore.deleting }
    }
}
