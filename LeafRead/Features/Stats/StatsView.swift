import SwiftUI
import SwiftData
import Charts

enum DurationFormat {
    static func short(_ seconds: Int) -> String {
        if seconds <= 0 { return "0 分钟" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分" : "\(hours) 小时"
        }
        if minutes > 0 { return "\(minutes) 分钟" }
        return "\(seconds) 秒"
    }

    static func hoursValue(_ seconds: Int) -> String {
        let hours = Double(seconds) / 3600.0
        if hours >= 10 { return String(format: "%.0f", hours) }
        return String(format: "%.1f", hours)
    }
}

struct DayStat: Identifiable {
    let day: Date
    let seconds: Int
    var id: Date { day }
}

struct StatsView: View {
    @Query(sort: \ReadingSession.startedAt, order: .reverse) private var sessions: [ReadingSession]
    @Query private var books: [Book]

    private var calendar: Calendar { Calendar.current }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    summaryGrid
                    weekCard
                    heatmapCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("阅读统计")
        }
    }

    // MARK: - 数据聚合

    private var dailySeconds: [Date: Int] {
        var map: [Date: Int] = [:]
        for session in sessions {
            let day = calendar.startOfDay(for: session.startedAt)
            map[day, default: 0] += session.seconds
        }
        return map
    }

    private var todaySeconds: Int {
        dailySeconds[calendar.startOfDay(for: .now)] ?? 0
    }

    private var totalSeconds: Int {
        sessions.reduce(0) { $0 + $1.seconds }
    }

    private var streakDays: Int {
        var day = calendar.startOfDay(for: .now)
        if (dailySeconds[day] ?? 0) == 0 {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while (dailySeconds[day] ?? 0) > 0 {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    private var finishedBooks: Int {
        books.filter { $0.finished || $0.progress >= 0.995 }.count
    }

    private var weekData: [DayStat] {
        let today = calendar.startOfDay(for: .now)
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DayStat(day: day, seconds: dailySeconds[day] ?? 0)
        }
    }

    /// 最近 12 周，每周 7 天，未来日期为 nil。
    private var heatmapWeeks: [[Date?]] {
        let today = calendar.startOfDay(for: .now)
        guard let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        return (0..<12).map { weekOffset in
            let weekStart = calendar.date(byAdding: .weekOfYear, value: weekOffset - 11, to: currentWeekStart) ?? currentWeekStart
            return (0..<7).map { dayOffset in
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) else { return nil }
                return day > today ? nil : day
            }
        }
    }

    private func heatColor(for day: Date?) -> Color {
        guard let day else { return Color.clear }
        let seconds = dailySeconds[day] ?? 0
        if seconds == 0 { return Color.primary.opacity(0.06) }
        if seconds < 600 { return DS.accent.opacity(0.25) }
        if seconds < 1800 { return DS.accent.opacity(0.45) }
        if seconds < 3600 { return DS.accent.opacity(0.7) }
        return DS.accent
    }

    private func weekdayLabel(_ index: Int) -> String {
        let symbols = calendar.veryShortWeekdaySymbols
        guard !symbols.isEmpty else { return "" }
        let symbolIndex = (index + calendar.firstWeekday - 1) % symbols.count
        return symbols[symbolIndex]
    }

    // MARK: - 视图

    private var summaryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            metricCard(title: "今日阅读", value: DurationFormat.short(todaySeconds), icon: "clock")
            metricCard(title: "连续阅读", value: "\(streakDays)", unit: "天", icon: "flame")
            metricCard(title: "累计时长", value: DurationFormat.hoursValue(totalSeconds), unit: "小时", icon: "hourglass")
            metricCard(title: "已读完", value: "\(finishedBooks)", unit: "本", icon: "checkmark.seal")
        }
    }

    private func metricCard(title: String, value: String, unit: String = "", icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.caption)
                Text(title).font(.caption)
            }
            .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !unit.isEmpty {
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.cardCorner, style: .continuous))
    }

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("最近 7 天").font(.subheadline.weight(.medium))
                Spacer()
                if totalSeconds == 0 {
                    Text("开始阅读后这里会出现数据").font(.caption).foregroundStyle(.secondary)
                }
            }
            Chart(weekData) { item in
                BarMark(
                    x: .value("日期", item.day, unit: .day),
                    y: .value("分钟", Double(item.seconds) / 60.0)
                )
                .foregroundStyle(DS.accent)
                .cornerRadius(5)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel()
                }
            }
            .frame(height: 170)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.cardCorner, style: .continuous))
    }

    private var heatmapCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("阅读日历 · 最近 12 周").font(.subheadline.weight(.medium))
                Spacer()
                HStack(spacing: 4) {
                    Text("少").font(.caption2).foregroundStyle(.secondary)
                    ForEach(0..<4, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(DS.accent.opacity([0.2, 0.4, 0.7, 1.0][level]))
                            .frame(width: 10, height: 10)
                    }
                    Text("多").font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(index % 2 == 0 ? weekdayLabel(index) : "")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .frame(width: 12, height: 16)
                    }
                }
                HStack(spacing: 3) {
                    ForEach(Array(heatmapWeeks.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 3) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(heatColor(for: day))
                                    .frame(width: 16, height: 16)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.cardCorner, style: .continuous))
    }
}
