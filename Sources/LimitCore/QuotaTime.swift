import Foundation

public enum QuotaTime {
    public static func updated(_ date: Date, now: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        return "\(parts.month ?? 0) 月 \(parts.day ?? 0) 日 " + time
    }

    public static func reset(_ date: Date, now: Date) -> String {
        let today = Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: now)
        return (today ? "今天 " : "") + updated(date, now: now)
    }

    public static func countdown(to date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds > 0 else { return "等待更新" }
        guard seconds >= 60 else { return "不到 1 分钟" }
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        if hours >= 24 {
            return "还有 \(hours / 24) 天" + (hours % 24 == 0 ? "" : " \(hours % 24) 小时")
        }
        if hours > 0 {
            return "还有 \(hours) 小时" + (minutes % 60 == 0 ? "" : " \(minutes % 60) 分")
        }
        return "还有 \(minutes) 分钟"
    }
}
