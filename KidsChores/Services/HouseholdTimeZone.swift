//
//  HouseholdTimeZone.swift
//  KidsChores
//
//  All user-facing dates/times must be shown in the *household* timezone, not
//  the device's (API reference). This provides an environment value carrying
//  that timezone plus formatting helpers, so components like TaskRow render
//  due times correctly regardless of where the device is.
//

import SwiftUI

private struct HouseholdTimeZoneKey: EnvironmentKey {
    static let defaultValue: TimeZone = .current
}

extension EnvironmentValues {
    var householdTimeZone: TimeZone {
        get { self[HouseholdTimeZoneKey.self] }
        set { self[HouseholdTimeZoneKey.self] = newValue }
    }
}

extension Date {
    /// Short time (e.g. "12:00 PM") in the given timezone.
    func shortTime(in tz: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = tz
        return formatted(style)
    }

    /// "Fri, Aug 4, 12:00 PM" style, in the given timezone.
    func longDayTime(in tz: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).hour().minute()
        style.timeZone = tz
        return formatted(style)
    }

    /// A calendar day/weekday label (e.g. "Friday, Aug 4") in the given timezone.
    func dayLabel(in tz: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).month().day()
        style.timeZone = tz
        return formatted(style)
    }
}
