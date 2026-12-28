enum BetaNoticeHarness {
    static let swift = #"""

    extension BetaChannelRound {
        static func joiningWhileDownloading() throws {
            try joinAsStableDownloads()
            BetaFeedStub.release("stable.json")
            OffMain.say("joined.offered", offers("0.9.0"))
            OffMain.say("joined.stillTold", poster.failures == ["0.8.1"])
        }

        static func joiningOffline() throws {
            try joinAsStableDownloads()
            BetaFeedStub.serve("stable.json", nil)
            BetaFeedStub.serve("beta.json", nil)
            BetaFeedStub.release("stable.json")
            OffMain.say("joined.checkFailed", settles {
                if case .failed(let reason, let m?) = updates.state { reason.contains("404") && m.version == "0.8.1" } else { false }
            })
        }

        private static func joinAsStableDownloads() throws {
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: true)
            OffMain.say("stable.offered", offers("0.8.1"))
            BetaFeedStub.serve("update.zip", archive)
            BetaFeedStub.hold("update.zip")
            OffMain.say("install.started", updates.install() == "0.8.1")
            OffMain.say("install.downloads", settles { BetaFeedStub.asked("update.zip") })
            try choose(beta: true)
            updates.notifier.defaults.set("0.8.1", forKey: UpdateNotifier.installingKey)
            BetaFeedStub.hold("stable.json")
            OffMain.say("joined.goesOn", updates.state.manifest?.version == "0.8.1" && !BetaFeedStub.asked("beta.json"))
            BetaFeedStub.release("update.zip")
            OffMain.say("joined.failed", settles { if case .failed(_, let m?) = updates.state { m.version == "0.8.1" } else { false } })
            OffMain.say("joined.told", settles { poster.failures == ["0.8.1"] })
        }

        static func clickingAnOldNotice() throws {
            var opened = 0
            updates.notifier.openAbout = { opened += 1 }
            updates.notifier.install = { updates.install() }
            try serve("stable.json", "0.8.1")
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            updates.respond(.update, version: nil)
            OffMain.say("earlier.opens", opened == 1 && updates.task == nil)
            updates.respond(.update, version: "0.8.1")
            OffMain.say("stable.opens", opened == 2 && updates.task == nil && updates.available?.version == "0.9.0")
            try choose(beta: false)
            OffMain.say("left.offered", offers("0.8.1"))
            updates.respond(.update, version: "0.9.0")
            OffMain.say("old.opens", opened == 3 && updates.task == nil && updates.available?.version == "0.8.1")
            BetaFeedStub.hold("update.zip")
            updates.respond(.update, version: "0.8.1")
            OffMain.say("offered.installs", opened == 3 && updates.task != nil)
        }

        static func replacingABeta() throws {
            for version in ["0.8.1", "0.9.1"] {
                try serve("stable.json", "0.8.0")
                try serve("beta.json", "0.9.0")
                try choose(beta: true)
                OffMain.say("\(version).before", offers("0.9.0"))
                poster.posted = ["0.9.0"]
                poster.failures = ["0.8.1", "0.9.0"]
                updates.defaults.set(["0.9.0"], forKey: UpdateNotifier.failedBetasKey)
                BetaFeedStub.serve("beta.json", nil)
                try serve("stable.json", version)
                updates.check(userInitiated: true)
                OffMain.say("\(version).offered", offers(version))
                OffMain.say("\(version).told", poster.posted.isEmpty && updates.notifier.lastNotified == version)
                OffMain.say("\(version).failuresStay", poster.failures == ["0.8.1", "0.9.0"])
                try choose(beta: false)
                OffMain.say("\(version).left", offers(version) && poster.failures == ["0.8.1"])
            }
        }

        static func pullingABetaBeingTold() throws {
            poster.waits = true
            try write(beta: true)
            updates.check(userInitiated: false)
            OffMain.say("on.asked", settles { poster.asked == 1 })
            BetaFeedStub.serve("beta.json", nil)
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: false)
            OffMain.say("pulled.offered", offers("0.8.1") && settles { poster.asked == 2 })
            poster.waits = false
            OffMain.say("pulled.told", settles { updates.notifier.lastNotified == "0.8.1" })
            _ = OffMain.pump(0.2)
            OffMain.say("pulled.onlyStable", poster.posted == ["0.8.1"] && updates.notifier.lastNotified == "0.8.1")
        }

        static func replacingABetaBeingStaged() throws {
            installs = true
            updates.checksInBackground = true
            updates.defaults.set(Date(timeIntervalSinceNow: -3 * 24 * 3600), forKey: AutomaticUpdateKeys.told)
            BetaFeedStub.serve("update.zip", archive)
            BetaFeedStub.hold("update.zip")
            try write(beta: true)
            updates.check(userInitiated: false)
            OffMain.say("on.staging", settles { BetaFeedStub.asked("update.zip") && staged.count == 1 })
            BetaFeedStub.serve("beta.json", nil)
            updates.check(userInitiated: false)
            OffMain.say("replaced.upToDate", isUpToDate())
            OffMain.say("replaced.discarded", settles { updates.quietTask == nil && staged.isEmpty })
        }

        static func joiningWhileStableIsTold() throws {
            poster.waits = true
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: false)
            OffMain.say("stable.asked", settles { poster.asked == 1 })
            try write(beta: true)
            updates.check(userInitiated: false)
            OffMain.say("joined.offered", offers("0.9.0") && settles { poster.asked == 2 })
            poster.waits = false
            OffMain.say("joined.told", settles { updates.notifier.lastNotified == "0.9.0" })
            _ = OffMain.pump(0.2)
            OffMain.say("joined.onlyBeta", poster.posted == ["0.9.0"] && updates.notifier.lastNotified == "0.9.0")
        }
    }
    """#
}
