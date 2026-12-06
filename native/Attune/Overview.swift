import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: AppStore
    @State private var horizon: Horizon = .month
    @State private var anchor = Days.start
    @State private var rawView = false
    @State private var metric: Metric = .sleep
    @State private var focus: Window?
    @State private var selectedDay: Date?
    var open: (Screen) -> Void

    private var windows: [Window] { Ledger.windows(anchor, horizon) }
    private var totals: TrendCount { store.ledger.totals(metric, in: period) }
    private var canCompare: Bool {
        (horizon == .month ? store.ledger.totals(in: period) : totals).setAside > 0
    }
    private var showingOriginal: Bool { rawView && canCompare }
    private var period: Window {
        Window(start: windows.first!.start, end: windows.last!.end,
               label: Days.text(anchor, horizon == .month ? "MMMM yyyy" : "yyyy"))
    }
    private var active: [Adjustment] { store.state.adjustments.filter { $0.status(on: store.state.day) == .active } }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            PageTitle(kicker: "", title: "Overview", detail: "")
            contextStrip
            trends
            patterns
        }
        .onChange(of: horizon) { _, _ in resetSelection() }
        .onChange(of: metric) { _, _ in
            focus = nil
            if horizon == .year { rawView = false }
        }
        .onChange(of: store.state.day) { old, new in
            if Days.calendar.isDate(anchor, equalTo: old, toGranularity: horizon == .month ? .month : .year) {
                anchor = new
                resetSelection()
            }
        }
    }

    private var contextStrip: some View {
        Button { open(.memory) } label: {
            HStack(spacing: 8) {
                Image(systemName: active.isEmpty ? "tray" : "checkmark.circle.fill").font(.subheadline).foregroundStyle(Theme.blue)
                Text(active.isEmpty ? "No active adjustments" : active.map { $0.reason.title }.joined(separator: ", "))
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text("Memory").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
                Chevron()
            }.padding(.horizontal, 13).frame(minHeight: 43).background(Theme.mist, in: RoundedRectangle(cornerRadius: 11))
        }.buttonStyle(.plain)
    }

    private var trends: some View {
        Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .center) {
                    Text(period.label).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button { shift(-1) } label: { controlIcon("chevron.left") }.buttonStyle(.plain)
                        .disabled(windows.first!.start <= Days.first).accessibilityLabel("Previous period")
                    Button { shift(1) } label: { controlIcon("chevron.right") }.buttonStyle(.plain)
                        .disabled(windows.last!.end >= store.state.day).accessibilityLabel("Next period")
                }
                HStack(spacing: 8) {
                    OverviewSelector(title: "View range", options: Horizon.allCases, selection: $horizon, label: \.rawValue)
                        .frame(maxWidth: 180)
                    Spacer(minLength: 4)
                    if canCompare {
                        Button(showingOriginal ? "Show counted" : "Show original") { rawView.toggle() }
                            .buttonStyle(.plain)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.blue)
                            .padding(.vertical, 8)
                    }
                }

                if horizon == .month {
                    dayCalendar
                    Divider()
                }

                OverviewSelector(title: "Health metric", options: Metric.allCases, selection: $metric,
                                 label: \.title, icon: \.icon)
                    .frame(maxWidth: 340)
                Text(countLabel(totals))
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.isHeader)

                if horizon == .month {
                    monthRanges
                } else {
                    yearTrend
                }
            }
        }
    }

    private var dayCalendar: some View {
        let ledger = store.ledger
        let logsByDay = Dictionary(grouping: ledger.records(in: period), by: \.day)
        return VStack(alignment: .leading, spacing: 9) {
            Eyebrow(title: "Unusual records by day")
            Text(showingOriginal ? "Before adjustments · Sleep, Activity and Cycle"
                                 : "Across Sleep, Activity and Cycle. Select a day to see its records.")
                .font(.caption).foregroundStyle(Theme.slate)
            DailyFlagCalendar(period: period, today: store.state.day,
                              totals: logsByDay.mapValues { ledger.totals(for: $0) },
                              selectedDay: $selectedDay, showingOriginal: showingOriginal)
                .frame(maxWidth: 500)
            if let selectedDay, let logs = logsByDay[selectedDay] {
                let count = ledger.totals(for: logs)
                let day = Days.text(selectedDay, "EEE, MMM d")
                let shown = showingOriginal ? count.raw : count.counted
                Eyebrow(title: "\(day) · \(shown) flagged")
                if !showingOriginal && count.setAside > 0 {
                    Text("\(count.setAside) set aside").font(.caption).foregroundStyle(Theme.slate)
                }
                ForEach(Metric.allCases.flatMap { metric in logs.filter { $0.metric == metric } }) { log in
                    RecordRow(log: log, ledger: ledger, showsMetric: true) { open(.record(log)) }
                }
            }
        }
    }

    private var monthRanges: some View {
        VStack(spacing: 0) {
            ForEach(windows.reversed()) { window in
                let count = store.ledger.totals(metric, in: window)
                Divider()
                if count.raw > 0 {
                    Button { select(window) } label: {
                        rangeLabel(window, count: count, expandable: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(focus == window ? .isSelected : [])
                    .accessibilityHint(focus == window ? "Hides records for this range" : "Shows records for this range")
                } else {
                    rangeLabel(window, count: count, expandable: false)
                }
                if focus == window {
                    records(in: window).padding(.bottom, 10)
                }
            }
        }
    }

    private func rangeLabel(_ window: Window, count: TrendCount, expandable: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Days.text(window.start, "MMM") + " " + window.label).font(.subheadline.weight(.semibold))
                Text(countLabel(count, includesOriginalLabel: false))
                    .font(.subheadline)
                    .foregroundStyle(expandable && count.counted > 0 ? Theme.gold : Theme.slate)
            }
            Spacer(minLength: 8)
            if expandable {
                Image(systemName: focus == window ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blue)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(minHeight: 48)
        .background(focus == window ? Theme.mist : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }

    private var yearTrend: some View {
        let counts = windows.map { store.ledger.totals(metric, in: $0) }
        return VStack(alignment: .leading, spacing: 10) {
            Text(showingOriginal ? "Original unusual records by month" : "Unusual records counted by month")
                .font(.subheadline).foregroundStyle(Theme.slate)
            YearTrendChart(windows: windows, counts: counts, focus: focus, showingOriginal: showingOriginal, select: select)
            if let focus {
                Divider()
                Text(focus.label + " · " + countLabel(store.ledger.totals(metric, in: focus), includesOriginalLabel: false))
                    .font(.subheadline.weight(.semibold))
                records(in: focus)
            }
        }
    }

    private func records(in window: Window) -> some View {
        let ledger = store.ledger
        let logs = ledger.records(metric, in: window)
        let events = logs.filter(\.unusual).reversed()
        return VStack(spacing: 6) {
            if events.isEmpty {
                Text(logs.isEmpty ? "No logs in this period." : "No unusual records in this period.")
                    .font(.subheadline).foregroundStyle(Theme.slate)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
            } else {
                ForEach(events.prefix(4)) { log in
                    RecordRow(log: log, ledger: ledger) { open(.record(log)) }
                }
                if events.count > 4 {
                    DisclosureGroup("Show all \(events.count) records") {
                        ForEach(events.dropFirst(4)) { log in
                            RecordRow(log: log, ledger: ledger) { open(.record(log)) }
                        }.padding(.top, 5)
                    }.font(.subheadline)
                }
            }
        }
    }

    private func countLabel(_ count: TrendCount, includesOriginalLabel: Bool = true) -> String {
        guard count.records > 0 else { return "No logs" }
        if !showingOriginal && count.setAside > 0 {
            return "\(count.counted) counted · \(count.setAside) set aside"
        }
        let value = showingOriginal ? count.raw : count.counted
        let unit = value == 1 ? String(metric.units.dropLast()) : metric.units
        let label = "\(value) unusual \(unit)"
        return showingOriginal && includesOriginalLabel ? label + " before adjustments" : label
    }

    private var patterns: some View {
        let ledger = store.ledger
        let current = ledger.usual(metric)
        let baseline = ledger.usual(metric, raw: true)
        return Card {
            HStack(alignment: .center, spacing: 9) {
                MetricGlyph(metric: metric)
                VStack(alignment: .leading, spacing: 3) {
                    Text(metric.stat).font(.subheadline.weight(.semibold))
                    Text(current.used == baseline.used ? "\(current.used) \(metric.units) used" : "\(current.used) of \(baseline.used) \(metric.units) used")
                        .font(.caption).foregroundStyle(Theme.slate)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(metric.format(current.value)).font(.subheadline.bold()).monospacedDigit()
                    if baseline.value != current.value {
                        Text("Original: " + metric.format(baseline.value)).font(.caption).foregroundStyle(Theme.slate)
                    }
                }
            }
            Text(ledger.coaching(metric, day: store.state.day)).font(.caption).foregroundStyle(Theme.slate)
            if ledger.reminder(metric, store.state.day) { Badge(metric.prompt + " paused", color: Theme.gold) }
        }
    }

    private func select(_ window: Window) {
        focus = focus == window ? nil : window
    }

    private func resetSelection() {
        focus = nil
        selectedDay = nil
        rawView = false
    }

    private func controlIcon(_ name: String) -> some View {
        Image(systemName: name).font(.caption.bold()).foregroundStyle(Theme.blue)
            .frame(width: 35, height: 35).background(Theme.mist, in: RoundedRectangle(cornerRadius: 8))
    }

    private func shift(_ direction: Int) {
        let unit: Calendar.Component = horizon == .month ? .month : .year
        let base = windows.first!.start
        if let next = Days.calendar.date(byAdding: unit, value: direction, to: base),
           Days.first <= next && next <= store.state.day {
            anchor = next
            resetSelection()
        }
    }
}

private struct DailyFlagCalendar: View {
    var period: Window
    var today: Date
    var totals: [Date: TrendCount]
    @Binding var selectedDay: Date?
    var showingOriginal: Bool

    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 7)
    private let fills = [Theme.canvas, Theme.tierFills[1], Theme.tierFills[3], Theme.blue]

    var body: some View {
        let calendar = Days.calendar
        let leading = calendar.component(.weekday, from: period.start) - 1
        let length = calendar.range(of: .day, in: .month, for: period.start)!.count

        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Days.weekdayNames, id: \.self) { weekday in
                    Text(weekday).font(.caption2).foregroundStyle(Theme.slate)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(leading + length), id: \.self) { index in
                    if index < leading {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    } else {
                        let offset = index - leading
                        dayCell(Days.add(period.start, offset), number: offset + 1)
                    }
                }
            }
            HStack(spacing: 5) {
                Text("Flags").foregroundStyle(Theme.slate)
                ForEach(fills.indices, id: \.self) { count in
                    Text("\(count)").fontWeight(.semibold).monospacedDigit()
                        .foregroundStyle(count >= 2 ? .white : Theme.ink)
                        .frame(width: 19, height: 18)
                        .background(fills[count], in: RoundedRectangle(cornerRadius: 4))
                }
                Spacer(minLength: 4)
                Text("– No logs").foregroundStyle(Theme.slate)
            }
            .font(.caption2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Darker cells have more flagged records, from zero to three. A dash means no logs.")
            if !showingOriginal && totals.values.contains(where: { $0.setAside > 0 }) {
                Text("• Set-aside records on that date").font(.caption2).foregroundStyle(Theme.slate)
                    .accessibilityHidden(true)
            }
        }
    }

    private func dayCell(_ day: Date, number: Int) -> some View {
        let count = totals[day] ?? TrendCount()
        let flags = showingOriginal ? count.raw : count.counted
        let tier = min(flags, fills.count - 1)
        let selected = selectedDay == day
        let hasLogs = count.records > 0
        let future = day > today
        let adjusted = !showingOriginal && count.setAside > 0
        let shape = RoundedRectangle(cornerRadius: 6)

        return Button { selectedDay = selected ? nil : day } label: {
            VStack(spacing: 1) {
                Text("\(number)").font(.caption.weight(flags > 0 ? .semibold : .regular))
                Text(future ? " " : hasLogs ? "\(flags)" : "–")
                    .font(.caption2.monospacedDigit().weight(.semibold))
            }
            .foregroundStyle(tier >= 2 ? .white : hasLogs ? Theme.ink : Theme.slate)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(hasLogs ? fills[tier] : Color.clear, in: shape)
            .overlay {
                shape.strokeBorder(selected ? Theme.ink : hasLogs ? .clear : Theme.edge,
                                   lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if adjusted {
                    Circle().fill(tier >= 2 ? .white : Theme.blue)
                        .frame(width: 5, height: 5).padding(4)
                }
            }
            .contentShape(shape)
            .opacity(future ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!hasLogs)
        .accessibilityLabel(Days.text(day, "EEEE, MMMM d"))
        .accessibilityValue(future ? "No logs yet" : hasLogs
                            ? "\(flags) flagged records" + (adjusted ? ", \(count.setAside) set aside" : "")
                            : "No logs")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct OverviewSelector<Option: Hashable>: View {
    var title: String
    var options: [Option]
    @Binding var selection: Option
    var label: KeyPath<Option, String>
    var icon: KeyPath<Option, String>? = nil

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button { selection = option } label: {
                    HStack(spacing: 6) {
                        if let icon {
                            Image(systemName: option[keyPath: icon])
                                .imageScale(.small)
                                .accessibilityHidden(true)
                        }
                        Text(option[keyPath: label])
                    }
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .white : Theme.slate)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(selected ? Theme.blue : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct YearTrendChart: View {
    var windows: [Window]
    var counts: [TrendCount]
    var focus: Window?
    var showingOriginal: Bool
    var select: (Window) -> Void

    private var maximum: Int { max(counts.map(displayedCount).max() ?? 0, 1) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            columns(windows.indices).frame(minWidth: 560)
            VStack(spacing: 10) {
                columns(0..<6)
                columns(6..<12)
            }
        }
    }

    private func columns(_ indices: Range<Int>) -> some View {
        HStack(spacing: 4) {
            ForEach(indices, id: \.self) { index in
                let window = windows[index]
                let count = counts[index]
                let value = displayedCount(count)
                Button { select(window) } label: {
                    VStack(spacing: 4) {
                        VStack(spacing: 3) {
                            Spacer(minLength: 0)
                            Text(count.records == 0 ? "—" : "\(value)")
                                .font(.caption2.weight(.medium)).monospacedDigit()
                            RoundedRectangle(cornerRadius: 3)
                                .fill(focus == window ? Theme.blue : Theme.blue.opacity(value > 0 ? 0.62 : 0.16))
                                .frame(width: 16, height: count.records == 0 ? 0 : max(2, 56 * CGFloat(value) / CGFloat(maximum)))
                        }.frame(height: 77)
                        Text(window.label).font(.caption2.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(focus == window ? Theme.mist : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Days.text(window.start, "MMMM"))
                .accessibilityValue(count.records == 0 ? "No logs" : "\(value) unusual records, \(count.setAside) set aside")
                .accessibilityAddTraits(focus == window ? .isSelected : [])
                .accessibilityHint(focus == window ? "Hides records for this month" : "Shows records for this month")
            }
        }
    }

    private func displayedCount(_ count: TrendCount) -> Int {
        showingOriginal ? count.raw : count.counted
    }
}

struct RecordRow: View {
    var log: HealthLog
    var ledger: Ledger
    var showsMetric = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                MetricGlyph(metric: log.metric)
                VStack(alignment: .leading, spacing: 4) {
                    Text(log.shown).font(.subheadline.weight(.semibold))
                    Text(showsMetric ? log.metric.title : Days.text(log.day)).font(.caption2).foregroundStyle(Theme.slate)
                }
                Spacer(minLength: 3)
                Text(ledger.excluded(log) ? "Set aside" : log.unusual ? "Unusual" : "Typical")
                    .font(.caption2.weight(.semibold)).foregroundStyle(ledger.excluded(log) ? Theme.green : Theme.slate)
                Chevron()
            }.padding(7).background(Theme.canvas, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }
}

struct SummaryView: View {
    @EnvironmentObject private var store: AppStore
    var open: (Screen) -> Void

    var body: some View {
        let ledger = store.ledger
        let latest = Metric.allCases.compactMap { ledger.records($0).last }
        let (unusual, other) = latest.reduce(into: (unusual: [HealthLog](), other: [HealthLog]())) { groups, log in
            if log.unusual && !ledger.excluded(log) {
                groups.unusual.append(log)
            } else {
                groups.other.append(log)
            }
        }

        PageTitle(kicker: "", title: "Summary", detail: Days.text(store.state.day, "EEEE, MMMM d"))
        ForEach(unusual + other) { log in
            SummaryRecordCard(log: log, ledger: ledger) { open(.record(log)) }
        }
        if !store.state.drafts.isEmpty {
            Card {
                Eyebrow(title: "Unfinished corrections")
                ForEach(store.state.drafts) { draft in
                    ActionButton(title: "Resume " + draft.metric.title.lowercased() + " draft", icon: "pencil", secondary: true) { open(.correction(draft)) }
                        .padding(.top, 5)
                }
            }
        }
    }
}

private struct SummaryRecordCard: View {
    var log: HealthLog
    var ledger: Ledger
    var action: () -> Void

    private var isSetAside: Bool { ledger.excluded(log) }
    private var needsReview: Bool { log.unusual && !isSetAside }
    private var status: String { isSetAside ? "Set aside" : log.unusual ? "Unusual" : "Typical" }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(log.metric.title).font(.headline)
                    Text(Days.text(log.day)).font(.subheadline).foregroundStyle(Theme.slate)
                    Spacer(minLength: 8)
                    Text(status).font(.caption.weight(.semibold))
                        .foregroundStyle(isSetAside ? Theme.green : needsReview ? Theme.gold : Theme.slate)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(log.shown).font(.title2.weight(.semibold)).monospacedDigit()
                    if let duration = log.sleepDuration {
                        Text(duration).font(.subheadline).monospacedDigit().foregroundStyle(Theme.slate)
                    }
                }
                Text(ledger.interpretation(log)).font(.subheadline).foregroundStyle(Theme.slate)
                HStack(spacing: 6) {
                    Text(needsReview ? "Review record" : "View record")
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(needsReview ? Theme.gold : Theme.slate)
                .padding(.horizontal, needsReview ? 10 : 0)
                .padding(.vertical, needsReview ? 5 : 0)
                .background(needsReview ? Theme.gold.opacity(0.10) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .padding(.top, 2)
                .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.ink)
        }
        .buttonStyle(SummaryRecordButtonStyle(highlighted: needsReview))
        .accessibilityHint("Opens the record and its details")
    }
}

private struct SummaryRecordButtonStyle: ButtonStyle {
    var highlighted: Bool

    func makeBody(configuration: Configuration) -> some View {
        CardBody(label: configuration.label, highlighted: highlighted, pressed: configuration.isPressed)
    }

    private struct CardBody<Label: View>: View {
        let label: Label
        let highlighted: Bool
        let pressed: Bool
        @State private var hovered = false
        @Environment(\.isFocused) private var focused

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 11)
            let interacting = hovered || pressed
            let fill = highlighted ? Theme.gold.opacity(interacting ? 0.13 : 0.06)
                : interacting ? Theme.mist : Color.white
            let border = focused ? Theme.blue : highlighted ? Theme.gold.opacity(interacting ? 0.75 : 0.45)
                : hovered ? Theme.blue : Theme.edge

            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background {
                    shape.fill(.white).overlay { shape.fill(fill) }
                }
                .overlay {
                    shape.strokeBorder(border, lineWidth: focused ? 2 : 1)
                        .allowsHitTesting(false)
                }
                .contentShape(shape)
                #if os(macOS)
                .onHover { hovered = $0 }
                #endif
        }
    }
}

struct AskView: View {
    @EnvironmentObject private var store: AppStore
    @State private var metric: Metric = .sleep
    @State private var asked: Int? = nil
    @State private var typed = ""
    @State private var typedQuestion: String? = nil
    @FocusState private var typing: Bool
    var open: (Screen) -> Void

    private var draftQuestion: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageTitle(kicker: "", title: "Ask Attune", detail: "Ask about patterns, adjustments, or what to try next.")
            OverviewSelector(title: "Health metric", options: Metric.allCases,
                             selection: Binding(get: { metric }, set: selectMetric),
                             label: \.title, icon: \.icon)
                .frame(maxWidth: 340)

            composer

            if let index = asked {
                answer(for: index)
            }

            suggestions
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Ask about your \(metric.title.lowercased())", text: $typed)
                .font(.body)
                .textFieldStyle(.plain)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)

            Button(action: send) {
                Image(systemName: "arrow.up").font(.body.weight(.semibold))
                    .foregroundStyle(draftQuestion.isEmpty ? Theme.slate : .white)
                    .frame(width: 44, height: 44)
                    .background(draftQuestion.isEmpty ? Theme.canvas : Theme.blue,
                                in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Send question")
            .disabled(draftQuestion.isEmpty)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(.white, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(typing ? Theme.blue : Theme.edge, lineWidth: typing ? 2 : 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Question composer")
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(title: "Suggested questions")
            VStack(spacing: 0) {
                ForEach(AskAnswer.questions.indices, id: \.self) { index in
                    if index > 0 { Divider().padding(.horizontal, 12) }
                    Button {
                        asked = index
                        typedQuestion = nil
                        typing = false
                    } label: {
                        let selected = asked == index && typedQuestion == nil
                        HStack(spacing: 12) {
                            Text(AskAnswer.questions[index])
                                .font(.subheadline.weight(selected ? .semibold : .medium))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: selected ? "checkmark" : "chevron.right")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(selected ? Theme.blue : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(asked == index && typedQuestion == nil ? .isSelected : [])
                }
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.edge).allowsHitTesting(false)
            }
        }
    }

    private func answer(for index: Int) -> some View {
        let matchedQuestion = AskAnswer.questions.indices.contains(index) ? AskAnswer.questions[index] : nil
        let ai = matchedQuestion == nil ? nil : AskAnswer.lookup(store.ledger, metric, index)
        return Card {
            Text(typedQuestion ?? matchedQuestion ?? "")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let typedQuestion, let matchedQuestion, typedQuestion != matchedQuestion {
                Text("Closest supported question: " + matchedQuestion)
                    .font(.caption).foregroundStyle(Theme.slate)
            }

            Text(ai?.text ?? fallback(index))
                .font(.body)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text(ai == nil ? "Rule-based" : AIUnderstanding.label)
                    .font(.caption)
                    .foregroundStyle(Theme.slate)
                Spacer(minLength: 8)
                if index == 1 {
                    Button { open(.memory) } label: {
                        Label("View adjustments", systemImage: "arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.blue)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func selectMetric(_ next: Metric) {
        guard next != metric else { return }
        metric = next
        asked = nil
        typedQuestion = nil
    }

    private func send() {
        let question = draftQuestion
        guard !question.isEmpty else { return }
        let match = AskAnswer.match(question)
        if let chosen = match.metric { metric = chosen }
        typedQuestion = question
        asked = match.question ?? -1
        typed = ""
        typing = false
    }

    /// Used when the current day or adjustments have no pre-generated answer.
    private func fallback(_ index: Int) -> String {
        let windows = Ledger.windows(store.state.day, .month)
        let month = Window(start: windows.first!.start, end: windows.last!.end, label: "")
        let counts = store.ledger.totals(metric, in: month)
        let usual = store.ledger.usual(metric), raw = store.ledger.usual(metric, raw: true)
        switch index {
        case -1:
            return "I can answer what stands out this month, how your adjustments change things, or what to try next. Try asking about one of those."
        case 0:
            return "This month has \(counts.raw) unusual records in the original logs and \(counts.counted) still counted. \(metric.rule)"
        case 1:
            if usual.used == raw.used { return "No records are set aside, so your \(metric.stat.lowercased()) is \(metric.format(usual.value)) from \(usual.used) \(metric.units)." }
            return "Your \(metric.stat.lowercased()) is \(metric.format(usual.value)) from \(usual.used) \(metric.units), compared with \(metric.format(raw.value)) without adjustments. Original records stay in history."
        default:
            return store.ledger.coaching(metric, day: store.state.day)
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var store: AppStore
    var open: (Screen) -> Void
    var body: some View {
        PageTitle(kicker: "", title: "Profile", detail: "")
        Card {
            HStack(spacing: 11) {
                Text("M").font(.title2.bold()).foregroundStyle(Theme.blue).frame(width: 51, height: 51).background(Theme.mist, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("Maya").font(.title3.bold())
                    Text("Fictional demo profile").font(.caption).foregroundStyle(Theme.slate)
                }
                Spacer()
            }
        }
        Card {
            VStack(alignment: .leading, spacing: 9) {
                Eyebrow(title: "Current situations")
                let live = store.state.adjustments.filter { $0.status(on: store.state.day) == .active }
                if live.isEmpty { Text("No active adjustments.").font(.subheadline).foregroundStyle(Theme.slate) }
                ForEach(live) { rule in
                    Button { open(.adjustment(rule.id)) } label: {
                        HStack { MetricGlyph(metric: rule.metric); Text(rule.reason.title); Spacer(); Chevron() }
                    }.buttonStyle(.plain)
                }
                ActionButton(title: "Memory", icon: "tray.full") { open(.memory) }
                ActionButton(title: "Follow-ups", icon: "bell", secondary: true) { open(.inbox) }
            }
        }
        Card {
            Eyebrow(title: "Data and privacy")
            Text("Fictional records, stored on this device. Claude Opus 5.5 read the example explanations and wrote the Ask Attune answers in advance; anything else uses rule-based text. Your exact wording is kept only if you choose.")
                .font(.caption).foregroundStyle(Theme.slate).padding(.vertical, 5)
            ActionButton(title: "Demo controls", icon: "calendar", secondary: true) { open(.demo) }
        }
    }
}
