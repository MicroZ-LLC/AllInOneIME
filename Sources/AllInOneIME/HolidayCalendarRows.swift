import AllInOneIMECore
import AppKit
import SwiftUI

struct HolidayCalendarRows: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var holidays = HolidayCalendars.shared

    var on: Bool { model.config.calendarHolidays && holidays.access != .notDetermined }

    var body: some View {
        BlockSection {
            BlockToggle(isOn: Binding(get: { on }, set: turn)) {
                titled(tr("倒数用「日历」里的节假日", "Count down to holidays in Calendar"), note)
            }
            if holidays.access == .denied {
                BlockRow {
                    Text(tr("没有权限读「日历」。在 系统设置 → 隐私与安全性 → 日历 里允许 AllInOneIME 完全访问。",
                            "No access to Calendar. Allow AllInOneIME full access in System Settings → Privacy & Security → Calendars."))
                        .font(.callout).foregroundStyle(Color.warningText).fixedSize(horizontal: false, vertical: true)
                } control: {
                    Button(tr("打开系统设置", "Open System Settings")) {
                        if let url = HolidayCalendarAccess.settingsURL { NSWorkspace.shared.openWithoutWaiting(url) }
                    }
                    .controlSize(.small)
                }
            } else if on, let calendars = holidays.calendars {
                ForEach(calendars) { calendar in BlockToggle(calendar.title, isOn: reads(calendar)) }
                if !calendars.contains(where: { $0.isNamedForHolidays || model.config.readsHolidays(from: $0) }) {
                    BlockRow {
                        Text(tr("「日历」里还没有节假日日历。在「日历」的设置里打开「显示节假日日历」，或在「文件」菜单里新建节假日日历，选国家或地区。",
                                "Calendar has no holiday calendar yet. In Calendar, turn on Show Holidays Calendar in its settings, or choose File → New Holiday Calendar and pick a country or region."))
                            .font(.callout).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
                    } control: {
                        Button(tr("打开「日历」", "Open Calendar"), action: openCalendar).controlSize(.small)
                    }
                }
            }
        }
        .disabled(!model.canSave || !model.autocompleteState.on)
        .onAppear(perform: look)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { _ in look() }
    }

    private var note: String {
        tr("打 离春节还有 这样的话时，也认你在「日历」里订阅的各国节假日。只读下面勾上的日历，只在这台 Mac 上看。",
           "Typing “days until Christmas” also knows the holidays of the countries you subscribe to in Calendar. Only the calendars turned on below are read, on this Mac only.")
    }

    func look() {
        guard model.persists, model.config.calendarHolidays || holidays.access == .denied else { return }
        holidays.followConfig()
        holidays.refresh()
    }

    private func followModel() { holidays.follow(HolidayCalendars.whileOn(model.config)) }

    func turn(_ on: Bool) {
        guard on else { return keep { $0.calendarHolidays = false } }
        Task {
            let allowed = await holidays.ask()
            if allowed || model.config.calendarHolidays { keep { $0.calendarHolidays = allowed } }
        }
    }

    func reads(_ calendar: HolidayCalendar) -> Binding<Bool> {
        Binding(get: { model.config.readsHolidays(from: calendar) }, set: { on in keep { $0.holidayCalendars[calendar.id] = on } })
    }

    private func keep(_ change: (inout Config) -> Void) {
        change(&model.config)
        model.save()
        followModel()
    }

    private func openCalendar() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
