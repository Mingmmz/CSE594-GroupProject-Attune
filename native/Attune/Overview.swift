import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: AppStore
    @State private var horizon: Horizon = .month
    @State private var anchor = Days.start
    @State private var rawView = false
    @State private var metric: Metric = .sleep
    @State private var focus: Window?
    var open: (Screen) -> Void

    private var windows: [Window] { Ledger.windows(anchor, horizon) }
    /// The original/counted switch only appears when this view has records set aside; otherwise both views are identical.
    private var canCompare: Bool { Metric.allCases.contains { store.ledger.totals($0, in: period).setAside > 0 } }
    private var showingOriginal: Bool { rawView && canCompare }
    private var period: Window {
        Window(start: windows.first!.start, end: windows.last!.end,
               label: Days.text(anchor, horizon == .month ? "MMMM yyyy" : "yyyy"))
    }
    private var inFocus: Window { focus ?? period }
    private var active: [Adjustment] { store.state.adjustments.filter { $0.status(on: store.state.day) == .active } }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            PageTitle(kicker: "", title: "Overview", detail: "")
            contextStrip
            trends
            #if os(macOS)
            HStack(alignment: .top, spacing: 15) { eventList; patterns }
            #else
            eventList
            patterns
            #endif
        }
        .onChange(of: store.state.day) { old, new in
            if Days.calendar.isDate(anchor, equalTo: old, toGranularity: horizon == .month ? .month : .year) {
                anchor = new
                focus = nil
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(period.label).font(.title2.bold()).tracking(-0.5)
                    }
                    Spacer(minLength: 3)
                    Button { shift(-1) } label: { controlIcon("chevron.left") }.buttonStyle(.plain)
                        .disabled(windows.first!.start <= Days.first).accessibilityLabel("Previous period")
                    Button { shift(1) } label: { controlIcon("chevron.right") }.buttonStyle(.plain)
                        .disabled(windows.last!.end >= store.state.day).accessibilityLabel("Next period")
                }
                HStack(spacing: 8) {
                    Picker("View range", selection: $horizon) {
                        ForEach(Horizon.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 220)
                        .onChange(of: horizon) { _, _ in focus = nil }
                    Spacer(minLength: 2)
                    if canCompare {
                        Button {
                            rawView = !showingOriginal
                        } label: {
                            Label(showingOriginal ? "Show counted" : "Show original", systemImage: showingOriginal ? "line.3.horizontal.decrease.circle" : "square.stack")
                                .font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
                                .padding(.horizontal, 9).frame(minHeight: 35)
                                .background(Theme.mist, in: Capsule())
                        }.buttonStyle(.plain).accessibilityHint("Switch between original and counted records")
                    }
                }
                Text(showingOriginal ? "Numbers count unusual records in each period." : "Numbers count unusual records in each period. A dot means some were set aside.")
                    .font(.caption).foregroundStyle(Theme.slate)
                HeatMap(windows: windows, ledger: store.ledger, metric: metric, focus: focus, rawView: showingOriginal) { chosenMetric, window in
                    metric = chosenMetric
                    focus = focus == window ? nil : window
                }
                HStack(spacing: 5) {
                    ForEach(Theme.tierLabels.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 3).fill(Theme.tierFills[index]).frame(width: 12, height: 12)
                        Text(Theme.tierLabels[index]).font(.caption2.monospacedDigit()).foregroundStyle(Theme.slate)
                        if index < Theme.tierLabels.count - 1 { Spacer().frame(width: 3) }
                    }
                    Spacer(minLength: 2)
                    Text("— No logs").font(.caption2).foregroundStyle(Theme.slate)
                }.accessibilityElement(children: .ignore)
                    .accessibilityLabel("Color key: zero, one, two to three, four to six, or seven or more unusual records. Dash means no logs.")
            }
        }
    }

    private var eventList: some View {
        let events = store.ledger.records(metric, in: inFocus).filter(\.unusual).reversed()
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Eyebrow(title: "Unusual records")
                    Spacer(minLength: 4)
                    if focus != nil {
                        Button("Clear range") { focus = nil }.font(.caption)
                    }
                }
                Picker("Records category", selection: $metric) {
                    ForEach(Metric.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                Text(focus.map { Days.range($0.start, $0.end) } ?? period.label)
                    .font(.caption).foregroundStyle(Theme.slate)
                if events.isEmpty {
                    Text(store.ledger.records(metric, in: inFocus).isEmpty ? "No records in this range." : "No unusual records in this range.")
                        .font(.subheadline).foregroundStyle(Theme.slate).padding(.vertical, 9)
                } else {
                    ForEach(Array(events.prefix(4))) { log in RecordRow(log: log, ledger: store.ledger) { open(.record(log)) } }
                    if events.count > 4 {
                        DisclosureGroup("Show all \(events.count) records") {
                            VStack(spacing: 7) {
                                ForEach(Array(events.dropFirst(4))) { log in RecordRow(log: log, ledger: store.ledger) { open(.record(log)) } }
                            }.padding(.top, 6)
                        }.font(.caption.weight(.semibold))
                    }
                }
            }
        }
    }

    private var patterns: some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                Eyebrow(title: "Your usual pattern")
                ForEach(Metric.allCases) { item in
                    let current = store.ledger.usual(item)
                    let baseline = store.ledger.usual(item, raw: true)
                    HStack(alignment: .center, spacing: 7) {
                        MetricGlyph(metric: item)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.stat).font(.subheadline.weight(.semibold))
                            Text(current.used == baseline.used ? "\(current.used) \(item.units) used" : "\(current.used) of \(baseline.used) \(item.units) used").font(.caption2).foregroundStyle(Theme.slate)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(item.format(current.value)).font(.subheadline.bold()).monospacedDigit()
                            if baseline.value != current.value {
                                Text("Original: " + item.format(baseline.value)).font(.caption2).foregroundStyle(Theme.slate)
                            }
                        }
                    }
                }
                Divider()
                Text(store.ledger.coaching(metric, day: store.state.day)).font(.caption).foregroundStyle(Theme.slate)
                if store.ledger.reminder(metric, store.state.day) { Badge(metric.prompt + " paused", color: Theme.gold) }
            }
        }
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
            anchor = next; focus = nil
        }
    }
}

struct HeatMap: View {
    var windows: [Window]
    var ledger: Ledger
    var metric: Metric
    var focus: Window?
    var rawView: Bool
    var select: (Metric, Window) -> Void

    var body: some View {
        if windows.count == 12 {
            ViewThatFits(in: .horizontal) {
                grid(windows).frame(minWidth: 540)
                VStack(spacing: 10) {
                    grid(Array(windows.prefix(6)))
                    grid(Array(windows.suffix(6)))
                }
            }
        } else {
            grid(windows)
        }
    }

    private func grid(_ slice: [Window]) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Color.clear.frame(width: 52, height: 15).accessibilityHidden(true)
                ForEach(slice) { segment in
                    Text(segment.label).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.slate)
                        .lineLimit(1).frame(maxWidth: .infinity).accessibilityHidden(true)
                }
            }
            ForEach(Metric.allCases) { row in
                HStack(spacing: 4) {
                    Text(row.title).font(.caption.weight(.medium)).lineLimit(1)
                        .frame(width: 52, alignment: .leading)
                    ForEach(slice) { segment in
                        let count = ledger.totals(row, in: segment)
                        let shown = rawView ? count.raw : count.counted
                        let tier = TrendCount.tier(for: shown)
                        Button { select(row, segment) } label: {
                            Text(count.records == 0 ? "—" : "\(shown)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(tier >= 3 ? .white : Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 33)
                                .background(count.records == 0 ? Color.white : Theme.tierFills[tier], in: RoundedRectangle(cornerRadius: 6))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6).strokeBorder(metric == row && focus == segment ? Theme.ink : Theme.edge, lineWidth: metric == row && focus == segment ? 2 : 1)
                                }
                                .overlay(alignment: .topTrailing) {
                                    if count.setAside > 0 && !rawView {
                                        Circle().fill(tier >= 3 ? Color.white : Theme.green).frame(width: 4, height: 4).padding(4)
                                    }
                                }
                        }.buttonStyle(.plain)
                            .accessibilityLabel(row.title + ", " + Days.range(segment.start, segment.end))
                            .accessibilityValue(count.records == 0 ? "No logs" : "\(shown) unusual records, \(count.setAside) set aside")
                    }
                }
            }
        }
    }
}

struct RecordRow: View {
    var log: HealthLog
    var ledger: Ledger
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                MetricGlyph(metric: log.metric)
                VStack(alignment: .leading, spacing: 4) {
                    Text(log.shown).font(.subheadline.weight(.semibold))
                    Text(Days.text(log.day)).font(.caption2).foregroundStyle(Theme.slate)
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

    var body: some View {
        PageTitle(kicker: "", title: "Ask Attune", detail: "")
        Card {
            Picker("Category", selection: Binding(get: { metric }, set: { metric = $0; asked = nil; typedQuestion = nil })) {
                ForEach(Metric.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            ForEach(AskAnswer.questions.indices, id: \.self) { index in
                Button { withAnimation(.easeOut(duration: 0.2)) { asked = index; typedQuestion = nil } } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "bubble.left").font(.subheadline)
                        Text(AskAnswer.questions[index]).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                    }
                    .foregroundStyle(asked == index && typedQuestion == nil ? .white : Theme.blue)
                    .padding(.horizontal, 12).padding(.vertical, 10).frame(minHeight: 44)
                    .background(asked == index && typedQuestion == nil ? Theme.blue : Theme.mist, in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                TextField("Ask your own question", text: $typed, axis: .vertical)
                    .font(.subheadline).lineLimit(1...3).focused($typing)
                    .submitLabel(.send).onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 28))
                        .foregroundStyle(typed.trimmingCharacters(in: .whitespaces).isEmpty ? Theme.edge : Theme.blue)
                }.buttonStyle(.plain).accessibilityLabel("Send question")
                .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.edge) }
        }
        if let index = asked {
            let ai = AskAnswer.questions.indices.contains(index) ? AskAnswer.lookup(store.ledger, metric, index) : nil
            Card {
                if let question = typedQuestion {
                    Text(question).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    if AskAnswer.questions.indices.contains(index) {
                        Text("Closest question: " + AskAnswer.questions[index]).font(.caption).foregroundStyle(Theme.slate)
                    }
                }
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(Theme.blue)
                    Spacer()
                    Badge(ai == nil ? "Rule-based" : AIUnderstanding.label)
                }
                Text(ai?.text ?? fallback(index)).font(.subheadline).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                ActionButton(title: "View adjustments", icon: "tray.full", secondary: true) { open(.memory) }
            }
            .id(metric.rawValue + String(index) + (typedQuestion ?? ""))
            .transition(.opacity)
        }
    }

    private func send() {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let found = AskAnswer.match(text)
        withAnimation(.easeOut(duration: 0.2)) {
            if let chosen = found.metric { metric = chosen }
            typedQuestion = text
            asked = found.question ?? -1
        }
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
