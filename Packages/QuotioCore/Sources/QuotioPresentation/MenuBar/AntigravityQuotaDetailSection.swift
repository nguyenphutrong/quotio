import QuotioDomain
import SwiftUI

struct AntigravityQuotaDetailSection: View {
    let quota: ProviderQuota
    let email: String
    let tokenUsage: AntigravityTokenUsageReport?

    static func isSummaryMetric(_ metric: QuotaMetric) -> Bool {
        metric.name.hasPrefix("antigravity-")
    }

    private var models: [QuotaMetric] {
        quota.models.filter(Self.isSummaryMetric)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AntigravityTokenAnalyticsSection(report: tokenUsage)

            Divider()

            HStack(alignment: .firstTextBaseline) {
                Text("antigravity.detail.title".localized())
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Spacer()
                Text(email)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Color.clear.frame(width: 150, height: 1)
                    Text("antigravity.detail.remaining".localized())
                        .frame(width: 126, alignment: .leading)
                    Text("antigravity.detail.used".localized())
                        .frame(width: 65, alignment: .trailing)
                    Text("antigravity.detail.reset".localized())
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                ForEach(models) { model in
                    quotaRow(model)
                }
            }

            HStack {
                Text("antigravity.detail.observed".localized())
                    .foregroundStyle(.secondary)
                Text(quota.lastUpdated, format: .dateTime.month().day().hour().minute())
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 10))
        }
        .padding(12)
    }

    private func quotaRow(_ model: QuotaMetric) -> some View {
        let valid = model.percentage.isFinite && (0...100).contains(model.percentage)
        let remaining = valid ? model.percentage : 0
        let used = 100 - remaining
        let tint: Color = used >= 90 ? .red : used >= 70 ? .orange : .green

        return HStack(spacing: 8) {
            Text(model.displayName)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.14))
                    if valid {
                        Capsule().fill(tint)
                            .frame(width: geometry.size.width * remaining / 100)
                    }
                }
            }
            .frame(width: 70, height: 5)
            Text(valid ? String(format: "%.0f%%", remaining) : "—")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(valid ? tint : .secondary)
                .frame(width: 48, alignment: .trailing)
            Text(valid ? String(format: "%.0f%%", used) : "—")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 65, alignment: .trailing)
            Group {
                if let reset = resetDate(model.resetTime) {
                    Text(reset, format: .dateTime.month().day().hour().minute())
                } else {
                    Text("—")
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func resetDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}
