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
                                 label: \.title, icon: \.icon, tint: \.tint)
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
        let marks = logsByDay.mapValues { logs in
            Metric.allCases.compactMap { metric -> DayMark? in
                let unusual = logs.filter { $0.metric == metric && $0.unusual }
                guard !unusual.isEmpty else { return nil }
                return DayMark(metric: metric, setAside: !showingOriginal && unusual.allSatisfy(ledger.excluded))
            }
        }
        return VStack(alignment: .leading, spacing: 9) {
            Eyebrow(title: "Days with unusual records")
            Text(showingOriginal ? "Before adjustments. Select a day to see its records." : "Select a day to see its records.")
                .font(.caption).foregroundStyle(Theme.slate)
            DailyFlagCalendar(period: period, today: store.state.day, logged: Set(logsByDay.keys), marks: marks,
                              selectedDay: $selectedDay, showingOriginal: showingOriginal)
                .frame(maxWidth: 500)
            if let selectedDay, let logs = logsByDay[selectedDay] {
                let count = ledger.totals(for: logs)
                let shown = showingOriginal ? count.raw : count.counted
                Eyebrow(title: Days.text(selectedDay, "EEE, MMM d"))
                Text(shown == 1 ? "1 unusual record" : "\(shown) unusual records")
                    + Text(!showingOriginal && count.setAside > 0 ? ", \(count.setAside) set aside" : "")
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

/// One category with an unusual record on a day. Set aside only when every unusual record of that category is.
private struct DayMark: Hashable {
    var metric: Metric
    var setAside: Bool
}

private struct DailyFlagCalendar: View {
    var period: Window
    var today: Date
    var logged: Set<Date>
    var marks: [Date: [DayMark]]
    @Binding var selectedDay: Date?
    var showingOriginal: Bool

    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 7)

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
            HStack(spacing: 12) {
                ForEach(Metric.allCases) { metric in
                    HStack(spacing: 4) { dot(DayMark(metric: metric, setAside: false)); Text(metric.title) }
                }
                if !showingOriginal && marks.values.contains(where: { $0.contains(where: \.setAside) }) {
                    HStack(spacing: 4) { dot(DayMark(metric: .sleep, setAside: true), color: Theme.slate); Text("Set aside") }
                }
            }
            .font(.caption2).foregroundStyle(Theme.slate)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("A dot for each category with an unusual record: Sleep, Activity, Cycle. Hollow dots are set aside.")
        }
    }

    private func dot(_ mark: DayMark, color: Color? = nil) -> some View {
        let tint = color ?? Theme.metric(mark.metric)
        return Circle()
            .fill(mark.setAside ? Color.clear : tint)
            .overlay { Circle().strokeBorder(tint, lineWidth: 1.5) }
            .frame(width: 7, height: 7)
    }

    private func dayCell(_ day: Date, number: Int) -> some View {
        let dayMarks = marks[day] ?? []
        let selected = selectedDay == day
        let hasLogs = logged.contains(day)
        let future = day > today
        let flagged = dayMarks.contains { !$0.setAside }
        let shape = RoundedRectangle(cornerRadius: 6)

        return Button { selectedDay = selected ? nil : day } label: {
            VStack(spacing: 4) {
                Text("\(number)").font(.caption.weight(dayMarks.isEmpty ? .regular : .semibold))
                    .foregroundStyle(hasLogs ? Theme.ink : Theme.slate.opacity(0.6))
                HStack(spacing: 3) {
                    ForEach(dayMarks, id: \.self) { dot($0) }
                }
                .frame(height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(flagged ? Theme.mist : Color.clear, in: shape)
            .overlay { if selected { shape.strokeBorder(Theme.blue, lineWidth: 2) } }
            .contentShape(shape)
            .opacity(future ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!hasLogs)
        .accessibilityLabel(Days.text(day, "EEEE, MMMM d"))
        .accessibilityValue(future ? "No logs yet" : !hasLogs ? "No logs" : dayMarks.isEmpty ? "No unusual records"
                            : dayMarks.map { $0.metric.title + ($0.setAside ? ", set aside" : "") }.joined(separator: "; "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct OverviewSelector<Option: Hashable>: View {
    var title: String
    var options: [Option]
    @Binding var selection: Option
    var label: KeyPath<Option, String>
    var icon: KeyPath<Option, String>? = nil
    var tint: KeyPath<Option, Color>? = nil

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                let color = tint.map { option[keyPath: $0] } ?? Theme.blue
                Button { selection = option } label: {
                    HStack(spacing: 6) {
                        if let icon {
                            Image(systemName: option[keyPath: icon])
                                .imageScale(.small)
                                .foregroundStyle(selected ? .white : tint == nil ? Theme.slate : color)
                                .accessibilityHidden(true)
                        }
                        Text(option[keyPath: label])
                    }
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .white : Theme.slate)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(selected ? color : .clear, in: RoundedRectangle(cornerRadius: 6))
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
                    Label { Text(log.metric.title) } icon: { Image(systemName: log.metric.icon).foregroundStyle(log.metric.tint) }
                        .font(.headline)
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
    @State private var thread: [AskMessage] = []
    @State private var thinking = false
    @State private var typed = ""
    @FocusState private var typing: Bool
    var open: (Screen) -> Void

    private var draftQuestion: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Suggested questions not yet asked about the current metric. Question 1 (how adjustments change the numbers)
    /// is not offered as a chip; a typed question about adjustments still reaches its answer.
    private var remaining: [Int] {
        [0, 2].filter { index in !thread.contains { $0.metric == metric && $0.question == index && $0.role == .user } }
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(kicker: "", title: "Ask Attune", detail: "Ask anything about your health data.")
                OverviewSelector(title: "Health metric", options: Metric.allCases,
                                 selection: Binding(get: { metric }, set: selectMetric),
                                 label: \.title, icon: \.icon, tint: \.tint)
                    .frame(maxWidth: 340)

                VStack(alignment: .leading, spacing: 12) {
                    AskBubble(message: AskMessage(role: .assistant, metric: metric,
                                                  text: "Hi! I can help you read your \(metric.title.lowercased()) records. Ask me anything, or start with a question below."))
                    ForEach(thread) { message in
                        if message.role == .note {
                            Text(message.text).font(.caption.weight(.semibold)).foregroundStyle(Theme.slate)
                                .frame(maxWidth: .infinity).padding(.vertical, 2)
                        } else {
                            AskBubble(message: message) { open(.memory) }
                        }
                    }
                    if thinking { TypingBubble() }
                    if !thinking && !remaining.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(remaining, id: \.self) { index in
                                Button { ask(label(index), question: index) } label: {
                                    Label(label(index), systemImage: "sparkles")
                                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.blue)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(Theme.mist, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Asks Attune this question")
                            }
                        }
                        .padding(.leading, 40)
                    }
                    Color.clear.frame(height: 1).id("end")
                }

                composer
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .onChange(of: thread.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: thinking) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
        }
    }

    /// How a suggested question reads for the current metric. With an adjustment in place, the stored answer to
    /// "What could help" uses the context the person gave, so it needs no separate question.
    private func label(_ index: Int) -> String {
        let topic = metric.title.lowercased()
        switch index {
        case 0: return "How has my \(topic) been lately?"
        case 1: return "How is my context changing my numbers?"
        default: return "What could help my \(topic)?"
        }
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
                    .frame(width: 40, height: 40)
                    .background(draftQuestion.isEmpty ? Theme.canvas : Theme.blue, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Send question")
            .disabled(draftQuestion.isEmpty || thinking)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(.white, in: Capsule())
        .overlay {
            Capsule().strokeBorder(typing ? Theme.blue : Theme.edge, lineWidth: typing ? 2 : 1).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Question composer")
    }

    private func selectMetric(_ next: Metric) {
        guard next != metric else { return }
        metric = next
        if !thread.isEmpty { thread.append(AskMessage(role: .note, metric: next, text: "Now asking about " + next.title)) }
    }

    private func send() {
        let question = draftQuestion
        guard !question.isEmpty, !thinking else { return }
        let match = AskAnswer.match(question)
        if let chosen = match.metric { selectMetric(chosen) }
        typed = ""
        typing = false
        ask(question, question: match.question ?? -1, typed: true)
    }

    /// Adds the person's message, shows Attune typing for a moment, then the stored answer for this exact state.
    private func ask(_ text: String, question index: Int, typed: Bool = false) {
        thread.append(AskMessage(role: .user, metric: metric, question: index, text: text))
        let ai = AskAnswer.questions.indices.contains(index) ? AskAnswer.lookup(store.ledger, metric, index) : nil
        let closest = typed && AskAnswer.questions.indices.contains(index) ? label(index) : nil
        let reply = AskMessage(role: .assistant, metric: metric, question: index, text: ai?.text ?? fallback(index),
                               source: ai == nil ? "Rule-based" : AIUnderstanding.label, closest: closest)
        thinking = true
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            thread.append(reply)
            thinking = false
        }
    }

    /// Used when the current day or adjustments have no pre-generated answer.
    private func fallback(_ index: Int) -> String {
        let windows = Ledger.windows(store.state.day, .month)
        let month = Window(start: windows.first!.start, end: windows.last!.end, label: "")
        let counts = store.ledger.totals(metric, in: month)
        let usual = store.ledger.usual(metric), raw = store.ledger.usual(metric, raw: true)
        switch index {
        case -1:
            return "I can tell you how your \(metric.title.lowercased()) has been lately, how your context changes your numbers, or what could help. Try asking about one of those."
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
            Text("Fictional records, stored on this device. An AI assistant (Claude Opus 5.5) read the example explanations and wrote the Ask Attune answers in advance; anything else uses rule-based text. Your exact wording is kept only if you choose.")
                .font(.caption).foregroundStyle(Theme.slate).padding(.vertical, 5)
            ActionButton(title: "Demo controls", icon: "calendar", secondary: true) { open(.demo) }
        }
    }
}


extension Metric {
    /// The category colour used for this metric everywhere in the app.
    var tint: Color { Theme.metric(self) }
}


struct AskMessage: Identifiable, Equatable {
    enum Role { case user, assistant, note }
    let id = UUID()
    var role: Role
    var metric: Metric
    var question: Int? = nil
    var text: String
    /// "AI Assistant" or "Rule-based" for answers; nil for the greeting.
    var source: String? = nil
    /// For typed questions, the suggested question whose answer is shown.
    var closest: String? = nil
}

private struct AskBubble: View {
    var message: AskMessage
    var openMemory: (() -> Void)? = nil

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 50)
                Text(message.text).font(.subheadline).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.blue, in: RoundedRectangle(cornerRadius: 18))
            }
            .accessibilityLabel("You: " + message.text)
        } else {
            HStack(alignment: .top, spacing: 8) {
                AskAvatar()
                VStack(alignment: .leading, spacing: 7) {
                    if let closest = message.closest {
                        Text("Answering: " + closest).font(.caption).foregroundStyle(Theme.slate)
                    }
                    Text(message.text).font(.subheadline).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if message.source != nil || message.question == 1 {
                        HStack {
                            if let source = message.source {
                                Text(source).font(.caption2.weight(.semibold)).foregroundStyle(Theme.slate)
                            }
                            Spacer(minLength: 6)
                            if message.question == 1, let openMemory {
                                Button("View adjustments", action: openMemory).font(.caption.weight(.semibold))
                            }
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.edge).allowsHitTesting(false) }
                Spacer(minLength: 24)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct AskAvatar: View {
    var body: some View {
        Image(systemName: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(.white)
            .frame(width: 30, height: 30).background(Theme.blue, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Shown for a moment before an answer appears. Answers are stored, so this is a presentation delay only.
private struct TypingBubble: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            AskAvatar()
            TimelineView(.animation) { context in
                let phase = context.date.timeIntervalSinceReferenceDate * 3
                HStack(spacing: 5) {
                    ForEach(0..<3) { i in
                        Circle().fill(Theme.slate)
                            .frame(width: 7, height: 7)
                            .opacity(0.3 + 0.7 * max(0, sin(phase - Double(i) * 0.8)))
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.edge) }
            }
            Spacer()
        }
        .accessibilityLabel("Attune is typing")
    }
}
