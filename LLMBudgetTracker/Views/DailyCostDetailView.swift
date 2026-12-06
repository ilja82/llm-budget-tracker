import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DailyCostDetailView: View {
    enum Page: String, CaseIterable, Identifiable {
        case dailyCosts
        case statistics

        var id: String { rawValue }

        var label: String {
            switch self {
            case .dailyCosts: return "Daily costs"
            case .statistics: return "Statistics"
            }
        }
    }

    @Environment(BudgetViewModel.self) private var viewModel
    @AppStorage(StorageKeys.ChartUI.modelSpendRange) private var rangeRaw: String = ModelRange.thisMonth.rawValue
    @State private var page: Page = .dailyCosts
    @State private var exportError: String?

    private var range: ModelRange {
        ModelRange(rawValue: rangeRaw) ?? .thisMonth
    }

    var body: some View {
        let now = Date()
        let selectedRange = range
        let rows = DailyCostBreakdown.rows(from: viewModel.dailyActivity, range: selectedRange, now: now)
        VStack(spacing: 0) {
            controls(rows: rows, selectedRange: selectedRange)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            Divider()
            switch page {
            case .dailyCosts:
                DailyCostListView(rows: rows)
            case .statistics:
                DashboardStatsView(
                    days: DashboardStats.days(viewModel.dailyActivity, range: selectedRange, now: now),
                    summary: DashboardStats.summary(from: viewModel.dailyActivity, range: selectedRange, now: now)
                )
            }
        }
        .frame(minWidth: 560, minHeight: 420)
        .alert("CSV export failed", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    private func controls(rows: [DailyCostRow], selectedRange: ModelRange) -> some View {
        VStack(spacing: 8) {
            HStack {
                Picker("Page", selection: $page) {
                    ForEach(Page.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if page == .dailyCosts {
                    Button("Export CSV…") {
                        export(rows: rows, range: selectedRange)
                    }
                    .disabled(rows.isEmpty)
                }
            }
            Picker("Range", selection: Binding(
                get: { range },
                set: { rangeRaw = $0.rawValue }
            )) {
                ForEach(ModelRange.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private func export(rows: [DailyCostRow], range: ModelRange) {
        let text = DailyCostCSV.text(rows: rows)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "daily-costs-\(range.rawValue)-\(formatter.string(from: Date())).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            exportError = error.localizedDescription
        }
    }
}

struct DailyCostListView: View {
    let rows: [DailyCostRow]

    var body: some View {
        if rows.isEmpty {
            DashboardEmptyState(text: "No daily spend data for this range")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                rangeHeader
                Divider()
                List {
                    ForEach(rows) { row in
                        DailyCostRowView(row: row)
                    }
                }
            }
        }
    }

    private var rangeHeader: some View {
        HStack {
            Text("Total for range")
                .foregroundStyle(.secondary)
            Spacer()
            Text(DashboardFormat.dollars(DailyCostBreakdown.rangeTotal(rows)))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct DailyCostRowView: View {
    let row: DailyCostRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(DashboardFormat.displayDate(row.date))
                    .font(.headline)
                if row.partsExceedTotal {
                    Text("parts ≠ total")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.orange.opacity(0.15), in: Capsule())
                        .help("The per-model amounts add up to more than the day total reported by LiteLLM.")
                }
                Spacer()
                Text(DashboardFormat.dollars(row.total))
                    .font(.headline)
                    .monospacedDigit()
            }
            ForEach(row.parts) { part in
                HStack {
                    Text(part.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(DashboardFormat.dollars(part.spend))
                        .monospacedDigit()
                    Text(DashboardFormat.share(part.spend, of: row.total))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
                .font(.callout)
                .padding(.leading, 12)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let parts = row.parts
            .map { "\($0.name) \(DashboardFormat.dollars($0.spend))" }
            .joined(separator: ", ")
        var label = "\(DashboardFormat.displayDate(row.date)): total \(DashboardFormat.dollars(row.total))"
        if !parts.isEmpty {
            label += "; \(parts)"
        }
        if row.partsExceedTotal {
            label += ". Parts exceed the total"
        }
        return label
    }
}

struct DashboardEmptyState: View {
    let text: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title3)
                .foregroundStyle(.tertiary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
