import SwiftUI
import SwiftData

struct AnalysisView: View {
    @Query private var expenses: [Expense]
    @Query private var incomeEntries: [IncomeEntry]
    @Query private var allSettings: [MonthSettings]

    @State private var period: AnalysisPeriod = .month
    @State private var selectedCategoryLabel: String?
    @State private var trendMetric: TrendMetric = .spending
    @State private var trendRange = 1
    @State private var chartMode: ScrubChart<FloatingPointFormatStyle<Double>.Currency>.Mode = .bars
    @State private var selectedDay: Date?
    @State private var showManual = false

    private enum TrendMetric: String, CaseIterable, Hashable {
        case spending = "Spending"
        case netSaved = "Net saved"
    }

    private var baseCurrency: String { AppDefaults.standard.baseCurrency }
    private var currentKey: String { MonthKey.key(for: Date()) }

    private var currencyWholeFormat: FloatingPointFormatStyle<Double>.Currency {
        FloatingPointFormatStyle<Double>.Currency(code: baseCurrency)
            .locale(Formatters.locale)
            .precision(.fractionLength(0))
    }

    private var currencyFormat: FloatingPointFormatStyle<Double>.Currency {
        FloatingPointFormatStyle<Double>.Currency(code: baseCurrency)
            .locale(Formatters.locale)
    }

    private var percentFormat: FloatingPointFormatStyle<Double>.Percent {
        FloatingPointFormatStyle<Double>.Percent()
            .locale(Formatters.locale)
            .precision(.fractionLength(0...1))
    }

    private var segmentsStyle: GlassSegmentsStyle {
        GlassSegmentsStyle(selectedInk: .white, indicatorTint: .accentColor, sounds: false)
    }

    private var spendingStatStyle: LiveStatStyle {
        var s = LiveStatStyle.standard
        s.up = Color(red: 0.95, green: 0.26, blue: 0.24)
        s.down = Color(red: 0.0, green: 0.72, blue: 0.58)
        s.chipInk = .white
        s.accent = .accentColor
        s.numeralSize = 26
        return s
    }

    private var positiveStatStyle: LiveStatStyle {
        var s = LiveStatStyle.standard
        s.up = Color(red: 0.0, green: 0.72, blue: 0.58)
        s.down = Color(red: 0.95, green: 0.26, blue: 0.24)
        s.chipInk = .white
        s.accent = .accentColor
        s.numeralSize = 26
        return s
    }

    private var ringStyle: RingBreakdownStyle {
        var s = RingBreakdownStyle.standard
        s.ink = .white
        return s
    }

    private var trendChartStyle: ScrubChartStyle {
        var s = ScrubChartStyle.standard
        s.accent = .accentColor
        s.ink = .white
        s.numeralSize = 34
        if trendMetric == .spending {
            s.up = Color(red: 0.95, green: 0.26, blue: 0.24)
            s.down = Color(red: 0.0, green: 0.72, blue: 0.58)
        } else {
            s.up = Color(red: 0.0, green: 0.72, blue: 0.58)
            s.down = Color(red: 0.95, green: 0.26, blue: 0.24)
        }
        return s
    }

    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView(
                        "No analytics yet",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Add your first expense or set up Wallet automation to see spending insights.")
                    )
                } else {
                    content
                }
            }
            .navigationTitle("Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showManual = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add expense")
                }
            }
            .sheet(isPresented: $showManual) { ManualEntrySheet() }
        }
    }

    private var content: some View {
        let today = Date()
        let kpis = AnalyticsCalculator.kpis(
            expenses: expenses,
            incomeEntries: incomeEntries,
            allSettings: allSettings,
            monthKey: currentKey,
            today: today,
            baseCurrency: baseCurrency
        )
        let breakdown = AnalyticsCalculator.categoryBreakdown(
            expenses: expenses,
            period: period,
            today: today,
            baseCurrency: baseCurrency
        )
        let trends = AnalyticsCalculator.trendSeries(
            expenses: expenses,
            incomeEntries: incomeEntries,
            allSettings: allSettings,
            firstUseMonth: AppDefaults.standard.firstUseMonth,
            today: today,
            baseCurrency: baseCurrency
        )
        let heatmapReport = AnalyticsCalculator.dailyVariableSpending(
            expenses: expenses,
            weeks: 16,
            today: today,
            baseCurrency: baseCurrency
        )
        let merchants = AnalyticsCalculator.topMerchants(
            expenses: expenses,
            period: period,
            limit: 5,
            today: today,
            baseCurrency: baseCurrency
        )

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    GlassSegments(
                        options: AnalysisPeriod.allCases,
                        selection: $period,
                        height: 36,
                        style: segmentsStyle
                    ) { $0.title }

                    kpiGrid(kpis)
                    categoryBreakdownCard(breakdown, today: today)
                    trendCard(trends)
                        .id("trend")
                    spendingRhythmCard(heatmapReport)
                    if !merchants.isEmpty {
                        topMerchantsCard(merchants, today: today)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-analysisScrollTo") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        proxy.scrollTo("trend", anchor: .top)
                    }
                }
                #endif
            }
        }
    }

    // MARK: - KPI Grid

    private func kpiGrid(_ kpis: AnalysisKPIs) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                LiveStat(
                    label: "Spent",
                    value: kpis.totalSpent.value.rounded(),
                    format: currencyWholeFormat,
                    delta: kpis.totalSpent.delta,
                    series: kpis.totalSpent.series,
                    tint: .accentColor,
                    style: spendingStatStyle
                )

                if let savings = kpis.savingsRate {
                    LiveStat(
                        label: "Savings rate",
                        value: savings.value,
                        format: percentFormat,
                        delta: savings.delta,
                        series: savings.series,
                        tint: .teal,
                        style: positiveStatStyle
                    )
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SAVINGS RATE")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                        Text("—")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("Set income in Settings")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .glassSurface(.rect(cornerRadius: 20))
                }
            }

            GridRow {
                LiveStat(
                    label: "Daily avg",
                    value: kpis.dailyVariableAvg.value,
                    format: currencyFormat,
                    delta: kpis.dailyVariableAvg.delta,
                    series: kpis.dailyVariableAvg.series,
                    tint: .indigo,
                    style: spendingStatStyle
                )

                LiveStat(
                    label: "Fixed share",
                    value: kpis.fixedShare.value,
                    format: percentFormat,
                    delta: kpis.fixedShare.delta,
                    series: kpis.fixedShare.series,
                    tint: .brown,
                    style: spendingStatStyle
                )
            }
        }
    }

    // MARK: - Category Breakdown

    private func categoryBreakdownCard(_ items: [CategoryBreakdownItem], today: Date) -> some View {
        let slices: [RingBreakdown<FloatingPointFormatStyle<Double>.Currency>.Slice] = items.map {
            .init(
                label: $0.category.rawValue,
                value: NSDecimalNumber(decimal: $0.total).doubleValue,
                color: $0.category.tint
            )
        }
        let selectedCategory = selectedCategoryLabel.flatMap { Category(rawValue: $0) }
        let bounds = period.dateRange(today: today)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Category breakdown")
                    .font(.headline)
                Spacer()
                Text(period.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
            }

            if slices.isEmpty {
                Text("No \(baseCurrency) spending in this period.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
            } else {
                RingBreakdown(
                    slices: slices,
                    thickness: 30,
                    format: currencyWholeFormat,
                    showsLegend: true,
                    selection: $selectedCategoryLabel,
                    style: ringStyle
                )

                if let category = selectedCategory {
                    NavigationLink {
                        FilteredExpensesView(
                            title: category.rawValue,
                            subtitle: period.title,
                            filter: ExpenseFilter(category: category, from: bounds.from, to: bounds.to)
                        )
                    } label: {
                        HStack {
                            CategoryIcon(category: category)
                            Text("View \(category.rawValue) expenses")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(category.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    // MARK: - Cashflow & Spending Trend

    private func trendCard(_ trends: TrendDatasets) -> some View {
        let activeRanges = trendMetric == .spending ? trends.spending : trends.netSaved
        let scrubSeries: [ScrubChart<FloatingPointFormatStyle<Double>.Currency>.Series] = activeRanges.map { range in
            .init(
                label: range.label,
                points: range.points.map { .init(date: $0.date, value: $0.value) }
            )
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Cashflow trend")
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        chartMode = chartMode == .bars ? .line : .bars
                    }
                } label: {
                    Image(systemName: chartMode == .bars ? "chart.xyaxis.line" : "chart.bar.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 34, height: 30)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(chartMode == .bars ? "Switch to line chart" : "Switch to bar chart")
            }

            GlassSegments(
                options: TrendMetric.allCases,
                selection: $trendMetric,
                height: 34,
                style: segmentsStyle
            ) { $0.rawValue }

            ScrubChart(
                series: scrubSeries,
                mode: chartMode,
                tint: trendMetric == .spending ? .accentColor : .teal,
                format: currencyWholeFormat,
                range: $trendRange,
                style: trendChartStyle
            )
            .frame(minHeight: 260)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    // MARK: - Spending Rhythm (Heatmap)

    private func spendingRhythmCard(_ report: DailySpendingReport) -> some View {
        let heatmapStyle = ActivityHeatmap.Style(
            accent: .teal,
            ground: Color(.secondarySystemGroupedBackground)
        )

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Spending rhythm")
                    .font(.headline)
                Spacer()
                Text("Last 30 days")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                rhythmStat(title: "No-spend", value: "\(report.noSpendDays) d")
                Spacer(minLength: 8)
                rhythmStat(title: "Avg spend day", value: Formatters.base(report.avgOnSpendDays))
                Spacer(minLength: 8)
                rhythmStat(title: "Peak day", value: report.peakDay.map { Formatters.base($0.amount) } ?? "—")
            }

            ActivityHeatmap(
                report.byDay,
                weeks: 16,
                showsSummary: false,
                selection: $selectedDay,
                messages: .init(title: "Daily variable spending", noActivity: "No spending"),
                style: heatmapStyle,
                valueLabel: { Formatters.base(Decimal($0)) }
            )

            Text("Daily variable spending \u{00B7} excludes fixed costs")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let day = selectedDay, let amount = report.byDay[Calendar.current.startOfDay(for: day)] {
                NavigationLink {
                    FilteredExpensesView(
                        title: Formatters.date.string(from: day),
                        subtitle: "Variable expenses",
                        filter: ExpenseFilter(from: day, to: day, excludeFixed: true)
                    )
                } label: {
                    HStack {
                        Text("\(Formatters.date.string(from: day)) \u{00B7} \(Formatters.base(Decimal(amount)))")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Inspect")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.teal)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.teal)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }

    private func rhythmStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Top Merchants

    private func topMerchantsCard(_ merchants: [MerchantSummary], today: Date) -> some View {
        let maxTotal = merchants.first.map { NSDecimalNumber(decimal: $0.total).doubleValue } ?? 1
        let bounds = period.dateRange(today: today)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Top merchants")
                    .font(.headline)
                Spacer()
                Text(period.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
            }

            VStack(spacing: 0) {
                ForEach(Array(merchants.enumerated()), id: \.element.id) { index, merchant in
                    let fraction = maxTotal > 0 ? NSDecimalNumber(decimal: merchant.total).doubleValue / maxTotal : 0
                    NavigationLink {
                        FilteredExpensesView(
                            title: merchant.displayName,
                            subtitle: period.title,
                            filter: ExpenseFilter(
                                from: bounds.from,
                                to: bounds.to,
                                merchantNormalizedExact: merchant.normalizedKey,
                                excludeFixed: true
                            )
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(merchant.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(merchant.primaryCategory.tint)
                                            .frame(width: 7, height: 7)
                                        Text("\(merchant.count)\u{00D7} \u{00B7} \(merchant.primaryCategory.rawValue)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 8)
                                Text(Formatters.base(merchant.total))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.secondary.opacity(0.15))
                                    Capsule().fill(merchant.primaryCategory.tint)
                                        .frame(width: max(geo.size.width * min(max(fraction, 0), 1), 6))
                                }
                            }
                            .frame(height: 5)
                            .padding(.leading, 28)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < merchants.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.rect(cornerRadius: 20))
    }
}
