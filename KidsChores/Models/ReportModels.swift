//
//  ReportModels.swift
//  KidsChores
//
//  Per-teen weekly report (ios-prd §8.5). ⚠️ No report endpoint exists in the
//  API yet — these model an assumed `GET /v1/reports/{member_id}?weeks=`
//  response (spec'd in docs/auth-endpoints.md).
//

import Foundation

/// One week's aggregates for a teen.
struct ReportWeek: Decodable, Identifiable {
    /// Week start, `YYYY-MM-DD` (household-local, Monday-start).
    let weekStart: String
    /// Completion rate = completed / (completed + missed); excused & cancelled
    /// are excluded. **`nil`** (not 0) when the week had no complete-or-missed
    /// tasks at all — render as a gap, never a 0% bar (API §11).
    let completionRate: Double?
    /// Number of excuses submitted that week.
    let excuseCount: Int
    /// Gross points earned that week (completions + bonuses; not claims/reversals).
    let pointsEarned: Int

    var id: String { weekStart }

    /// Parsed week-start for chart axes.
    var date: Date { Self.formatter.date(from: weekStart) ?? .now }

    enum CodingKeys: String, CodingKey {
        case weekStart = "week_start"
        case completionRate = "completion_rate"
        case excuseCount = "excuse_count"
        case pointsEarned = "points_earned"
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

struct Report: Decodable {
    let weeks: [ReportWeek]
}
