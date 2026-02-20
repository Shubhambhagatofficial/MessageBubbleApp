import Foundation

/// Converts a `Date` into a human-readable relative string.
///
/// Rules (applied top-to-bottom, first match wins):
/// ```
/// < 60 seconds  →  "Just now"
/// < 60 minutes  →  "5m ago"
/// same day      →  "3h ago"
/// yesterday     →  "Yesterday"
/// this year     →  "Dec 20"
/// older         →  "Dec 20, 2023"
/// ```
enum RelativeTimestampFormatter {

    // Cached — DateFormatter allocation is expensive.
    private static let monthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    private static let monthDayYearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f
    }()

    static func format(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        let minutes = Int(seconds / 60)
        let hours   = Int(seconds / 3_600)
        let calendar = Calendar.current

        switch seconds {
        case ..<60:
            return "Just now"
        case 60..<3_600:
            return "\(minutes)m ago"
        default:
            if calendar.isDateInToday(date)     { return "\(hours)h ago" }
            if calendar.isDateInYesterday(date) { return "Yesterday" }

            if calendar.isDate(date, equalTo: now, toGranularity: .year) {
                return monthDayFormatter.string(from: date)
            }
            return monthDayYearFormatter.string(from: date)
        }
    }
}
