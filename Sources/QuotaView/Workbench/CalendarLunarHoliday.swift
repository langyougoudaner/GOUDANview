import Foundation

enum CalendarWorkbenchV21Lunar {
    private static var chineseCalendar: Calendar = {
        var calendar = Calendar(identifier: .chinese)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }()

    static func label(for date: Date) -> String {
        if let festival = festival(for: date) { return festival }
        if let holiday = CalendarWorkbenchV21Holiday.info(for: date)?.name { return holiday }
        let components = chineseCalendar.dateComponents([.month, .day, .isLeapMonth], from: date)
        guard let month = components.month, let day = components.day else { return "" }
        if day == 1 {
            let prefix = components.isLeapMonth == true ? "闰" : ""
            return "\(prefix)\(monthName(month))月"
        }
        return dayName(day)
    }

    static func isFestival(_ date: Date) -> Bool {
        festival(for: date) != nil || CalendarWorkbenchV21Holiday.info(for: date)?.name != nil
    }

    private static func festival(for date: Date) -> String? {
        let components = chineseCalendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else { return nil }
        switch (month, day) {
        case (1, 1): return "春节"
        case (1, 15): return "元宵节"
        case (5, 5): return "端午节"
        case (7, 7): return "七夕"
        case (7, 15): return "中元节"
        case (8, 15): return "中秋节"
        case (9, 9): return "重阳节"
        case (12, 8): return "腊八节"
        default: return nil
        }
    }

    private static func monthName(_ month: Int) -> String {
        let names = ["", "正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
        return names.indices.contains(month) ? names[month] : ""
    }

    private static func dayName(_ day: Int) -> String {
        let names = ["", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                     "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                     "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]
        return names.indices.contains(day) ? names[day] : ""
    }
}

enum CalendarWorkbenchV21Holiday {
    enum DayType {
        case rest
        case work

        var shortLabel: String { self == .rest ? "休" : "班" }
    }

    struct Info {
        let type: DayType
        let name: String?
    }

    /// Official 2026 holiday/workday arrangement published by the General
    /// Office of the State Council (2025-11-04). Years without an official
    /// table intentionally show no guessed rest/work marker.
    private static let official2026: [String: Info] = {
        var values: [String: Info] = [:]
        func rest(_ dates: [String], _ name: String) {
            dates.forEach { values[$0] = Info(type: .rest, name: name) }
        }
        func work(_ dates: [String]) {
            dates.forEach { values[$0] = Info(type: .work, name: nil) }
        }
        rest(["2026-01-01", "2026-01-02", "2026-01-03"], "元旦")
        work(["2026-01-04"])
        rest((15...23).map { String(format: "2026-02-%02d", $0) }, "春节")
        work(["2026-02-14", "2026-02-28"])
        rest((4...6).map { String(format: "2026-04-%02d", $0) }, "清明节")
        rest((1...5).map { String(format: "2026-05-%02d", $0) }, "劳动节")
        work(["2026-05-09"])
        rest((19...21).map { String(format: "2026-06-%02d", $0) }, "端午节")
        rest((25...27).map { String(format: "2026-09-%02d", $0) }, "中秋节")
        work(["2026-09-20"])
        rest((1...7).map { String(format: "2026-10-%02d", $0) }, "国庆节")
        work(["2026-10-10"])
        return values
    }()

    static func info(for date: Date) -> Info? {
        official2026[dateKey(date)]
    }

    private static func dateKey(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}
