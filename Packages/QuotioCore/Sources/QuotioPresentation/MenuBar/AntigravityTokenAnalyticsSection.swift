import Foundation
import QuotioDomain
import SwiftUI

struct AntigravityTokenAnalyticsSection: View {
    let report: AntigravityTokenUsageReport?
    @State private var mode: AnalyticsTrendMode = .daily

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("antigravity.tokens.title".localized())
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Spacer()
                Text("antigravity.tokens.scope".localized())
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            if let report, report.coverage != .unavailable {
                let today = report.asOf
                let yesterday = report.calendar.date(byAdding: .day, value: -1, to: today) ?? today
                AnalyticsMetricStripView(rows: [
                    row("total", "antigravity.tokens.total", report.total.total, report: report),
                    row("peak", "antigravity.tokens.peak", report.peakDaily, report: report),
                    row("streak", "antigravity.tokens.streak", Int64(report.currentStreak(relativeTo: today)), report: report, days: true),
                    row("longest", "antigravity.tokens.longest", Int64(report.longestStreak), report: report, days: true)
                ])
                AnalyticsMetricStripView(rows: [
                    row("today", "antigravity.tokens.today", report.counts(on: today).total, report: report),
                    row("yesterday", "antigravity.tokens.yesterday", report.counts(on: yesterday).total, report: report),
                    row("last30", "antigravity.tokens.last30", report.counts(lastDays: 30, relativeTo: today).total, report: report)
                ])

                HStack(spacing: 8) {
                    Text("antigravity.tokens.trend".localized())
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                    Spacer()
                    if !report.days.isEmpty { AnalyticsTrendModePicker(selection: $mode) }
                }
                if report.days.isEmpty {
                    Text("antigravity.tokens.empty".localized())
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                } else {
                    UsageTrendHeatmap(points: points(report), mode: mode, endingAt: report.asOf)
                        .id(mode)
                }

                HStack(spacing: 5) {
                    Text("antigravity.tokens.input".localized())
                    Text(compact(report.total.input)).fontWeight(.medium)
                    Spacer()
                    Text("antigravity.tokens.output".localized())
                    Text(compact(report.total.output)).fontWeight(.medium)
                    Spacer()
                    Text("antigravity.tokens.cache".localized())
                    Text(compact(report.total.cacheRead + report.total.cacheWrite)).fontWeight(.medium)
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)

                if report.coverage == .partial {
                    Label("antigravity.tokens.partial".localized(), systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("antigravity.tokens.note".localized())
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("antigravity.tokens.unavailable".localized())
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ id: String, _ title: String, _ value: Int64,
                     report: AntigravityTokenUsageReport, days: Bool = false) -> QuotaAnalyticsRow {
        let available = report.coverage == .available || value > 0
        let prefix = report.coverage == .partial && value > 0 ? "≥" : ""
        let number = days ? String(value) + " " + "antigravity.tokens.days".localized() : compact(value)
        return QuotaAnalyticsRow(id: id, title: title.localized(),
                                 value: available ? prefix + number : "—", isAvailable: available)
    }

    private func points(_ report: AntigravityTokenUsageReport) -> [QuotaAnalyticsPoint] {
        let formatter = DateFormatter()
        formatter.calendar = report.calendar
        formatter.timeZone = report.calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return report.days.map {
            QuotaAnalyticsPoint(
                date: formatter.string(from: $0.date),
                value: Double($0.counts.total),
                label: formatter.string(from: $0.date),
                valueLabel: compact($0.counts.total) + " tokens"
            )
        }
    }

    private func compact(_ value: Int64) -> String {
        let units: [(Double, String)] = [(1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")]
        for (scale, suffix) in units where Double(value) >= scale {
            return String(format: "%.1f", Double(value) / scale) + suffix
        }
        return String(value)
    }
}
