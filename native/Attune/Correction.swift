import SwiftUI

struct RecordView: View {
    @EnvironmentObject private var store: AppStore
    var log: HealthLog
    var open: (Screen) -> Void
    var close: () -> Void

    var body: some View {
        SheetFrame(title: log.metric.title, subtitle: Days.text(log.day, "EEEE, MMMM d"), close: close) {
            let rules = store.ledger.adjustments(log.metric, log.day)
            let excluded = store.ledger.excluded(log)
            if !rules.isEmpty {
                Card(12) {
                    HStack {
                        Image(systemName: "checkmark.circle").foregroundStyle(Theme.green)
                        Text(excluded ? "Not counted in trends" : "Counts with context").font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("View memory") { open(.memory) }.font(.caption)
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        MetricGlyph(metric: log.metric)
                        Text(log.metric.measure).font(.headline)
                        Spacer()
                        Badge(excluded ? "Set aside" : log.unusual ? "Unusual" : "Typical", color: excluded ? Theme.green : Theme.blue)
                    }
                    Text(log.shown).font(.system(size: 42, weight: .semibold)).monospacedDigit()
                    if let duration = log.sleepDuration {
                        RecordFacts(duration: duration)
                    } else if let note = log.note {
                        Text(note).font(.caption).foregroundStyle(Theme.slate)
                    } else if log.metric == .activity {
                        Text("Daily goal: 8,000 steps").font(.caption).foregroundStyle(Theme.slate)
                    } else if log.metric == .cycle {
                        Text("Period start logged " + Days.text(log.day) + ".").font(.caption).foregroundStyle(Theme.slate)
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.ledger.finding(log)).font(.subheadline)
                    Text(log.metric.rule).font(.caption).foregroundStyle(Theme.slate)
                    if !rules.isEmpty {
                        Divider()
                        ForEach(rules) { rule in
                            Button { open(.adjustment(rule.id)) } label: {
                                HStack { Text(rule.reason.title).font(.subheadline); Spacer(); Chevron() }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            let draft = store.draft(for: log)
            ActionButton(title: store.state.drafts.contains(where: { $0.id == draft.id }) ? "Resume correction" : "Not Typical",
                         icon: "pencil.line") { open(.correction(draft)) }

            if log.metric == .sleep {
                Card {
                    Eyebrow(title: "Recent nights")
                    let lastSeven = store.ledger.records(.sleep).filter { $0.day <= log.day }.suffix(7)
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(lastSeven)) { item in
                            VStack(spacing: 3) {
                                Text("\(item.value)").font(.caption2.monospacedDigit())
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(store.ledger.excluded(item) ? Color.clear : Theme.tierFills[2])
                                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.blue.opacity(0.57), lineWidth: store.ledger.excluded(item) ? 1 : 0) }
                                    .frame(height: CGFloat(item.value) * 0.58)
                                Text(Days.text(item.day, "d")).font(.caption2).foregroundStyle(Theme.slate)
                            }.frame(maxWidth: .infinity)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Days.text(item.day) + ", score \(item.value), " + (store.ledger.excluded(item) ? "set aside" : "counted"))
                        }
                    }.padding(.top, 5)
                    if lastSeven.contains(where: store.ledger.excluded) {
                        Text("Outlined = set aside from the usual estimate").font(.caption2).foregroundStyle(Theme.slate)
                    }
                }
            }
        }
    }
}

struct RecordFacts: View {
    var duration: String

    var body: some View {
        VStack(spacing: 0) {
            fact("Duration", duration)
            fact("Bedtime", "2:10 a.m.")
            fact("Interruptions", "1")
            fact("Deep sleep", "21%")
        }.padding(.horizontal, 9).background(Theme.canvas, in: RoundedRectangle(cornerRadius: 9))
    }

    private func fact(_ key: String, _ value: String) -> some View {
        HStack { Text(key); Spacer(); Text(value).foregroundStyle(Theme.slate) }
            .font(.caption).padding(.vertical, 6)
    }
}

struct CorrectionView: View {
    @EnvironmentObject private var store: AppStore
    @State private var draft: Draft
    @State private var phase: Phase = .context
    @FocusState private var writing: Bool
    @State private var original: Ledger?
    @State private var showError = false
    @State private var confirmDiscard = false
    let open: (Screen) -> Void
    let home: () -> Void
    let close: () -> Void

    enum Phase: Int {
        case context, scope, review, applied
        var title: String {
            switch self { case .context: "Context"; case .scope: "Dates"; case .review: "Review"; case .applied: "Saved" }
        }
        var previous: Self? { Self(rawValue: rawValue - 1) }
    }

    init(draft: Draft, open: @escaping (Screen) -> Void, home: @escaping () -> Void, close: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.open = open; self.home = home; self.close = close
    }

    var body: some View {
        SheetFrame(title: phase == .applied ? "Adjustment saved" : "Not Typical",
                   subtitle: draft.metric.title + " on " + Days.text(draft.anchor),
                   back: phase == .context ? nil : { if phase == .applied { home() } else { goBack() } },
                   close: close, footer: AnyView(footer)) {
            if phase != .applied {
                progress
                if draft.editing { Badge("Editing saved adjustment") }
                if phase == .context || phase == .review { originalRecord }
            }
            switch phase {
            case .context: context
            case .scope: scope
            case .review: review(saved: false)
            case .applied: review(saved: true)
            }
        }
        .id(phase)
        .onChange(of: draft) { _, next in if phase != .applied { store.save(next) } }
        .confirmationDialog("Discard this draft?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard draft", role: .destructive) { store.discard(draft.id); close() }
            Button("Keep editing", role: .cancel) {}
        } message: { Text("This removes the unfinished text and choices from this device.") }
    }

    private var originalRecord: some View {
        Card(12) {
            HStack(spacing: 8) {
                MetricGlyph(metric: draft.metric)
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.ledger.on(draft.metric, draft.anchor)?.shown ?? draft.metric.measure).font(.subheadline.bold())
                    Text("Your original records are kept.").font(.caption).foregroundStyle(Theme.slate)
                }
                Spacer()
            }
        }
    }

    private var progress: some View {
        HStack(spacing: 8) {
            ForEach([Phase.context, .scope, .review], id: \.rawValue) { step in
                let current = phase == step
                let completed = phase.rawValue > step.rawValue
                Label(step.title, systemImage: completed ? "checkmark.circle.fill" : "\(step.rawValue + 1).circle")
                    .font(.subheadline.weight(current ? .semibold : .medium))
                    .foregroundStyle(current || completed ? Theme.blue : Theme.slate)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(current ? Theme.mist : .clear, in: RoundedRectangle(cornerRadius: 7))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(phase.rawValue + 1) of 3, \(phase.title)")
    }

    private var context: some View {
        Card {
            Text("Add context").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("Choose a reason or describe what happened in your own words.")
                .font(.subheadline).foregroundStyle(Theme.slate)

            VStack(spacing: 0) {
                ForEach(draft.metric.options + [.other]) { reason in
                    if reason != draft.metric.options.first { Divider().padding(.horizontal, 10) }
                    reasonRow(reason)
                }
            }
            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 9))

            Text("Explanation").font(.subheadline.weight(.semibold))
            TextField("Describe what happened…",
                      text: Binding(get: { draft.note }, set: { draft.editExplanation($0) }), axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.plain).padding(10)
                .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 9))
                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.edge).allowsHitTesting(false) }
                .focused($writing)
                .accessibilityIdentifier("correction-explanation")
                .accessibilityLabel("Explanation")

            Toggle("Save my explanation", isOn: $draft.keepNote)
                .font(.subheadline)
                .disabled(draft.explanation.isEmpty)
        }
    }

    private func reasonRow(_ reason: Reason) -> some View {
        let selected = draft.reason == reason
        return Button {
            draft.toggleReason(reason)
            if reason == .other { writing = draft.reason == .other }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.blue : Theme.slate)
                    .accessibilityHidden(true)
                Text(reason == .other ? "Something else" : reason.title)
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                Spacer(minLength: 6)
                if selected {
                    Text("Clear").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(selected ? Theme.mist : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Clears this reason" : "Selects this reason")
    }

    /// With an AI suggestion, the person decides in one place (the suggestion card). The manual controls
    /// appear only after "Adjust it myself", or when the reply asks them to pick the start.
    private var manualScope: Bool {
        !(draft.understanding != nil && draft.aiNote == draft.note) || draft.aiSkipped == true || draft.chosenAnswer?.pickStart == true
    }

    private var scope: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft.understanding != nil, draft.aiNote == draft.note, let ai = draft.suggestion {
                if draft.aiSkipped == true {
                    // The person is editing it themselves: the suggestion shrinks to one line they can return to.
                    HStack(spacing: 10) {
                        AIAvatar(size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("AI suggested").font(.caption.weight(.semibold)).foregroundStyle(Theme.slate)
                            Text(suggestedDates(ai, pickStart: false) + ", " + ai.mode.short.lowercased())
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        }
                        Spacer(minLength: 6)
                        Button { draft.reopenQuestion(); draft.restoreSuggestion() } label: {
                            Text("Use it").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(Theme.blue, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Use the AI suggestion")
                    }
                    .padding(12)
                    .background(Theme.mist, in: RoundedRectangle(cornerRadius: 14))
                } else {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                AIAvatar()
                                Text("AI suggested adjustment").font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                                Spacer()
                                Badge(AIUnderstanding.label)
                            }
                            if let summary = draft.claudeSummary {
                                Text(summary).font(.subheadline).foregroundStyle(Theme.slate)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 6) {
                                GridRow {
                                    suggestionName("Reason")
                                    Text(ai.reason.title).font(.subheadline.weight(.semibold))
                                }
                                GridRow {
                                    suggestionName("Dates")
                                    Text(suggestedDates(ai, pickStart: draft.chosenAnswer?.pickStart == true)).font(.subheadline.weight(.semibold))
                                }
                                GridRow {
                                    suggestionName("In your trends")
                                    Text(ai.mode.short).font(.subheadline.weight(.semibold))
                                }
                            }
                            .padding(.vertical, 2)
                            ClaudeQuestion(draft: $draft) {}
                            if draft.understanding?.followUp == nil {
                                EditMyselfButton { draft.skipQuestion() }
                            }
                            EditExplanationLink { phase = .context }
                        }
                    }
                }
            }
            if manualScope {
            Card {
                VStack(alignment: .leading, spacing: 9) {
                    Text("In your trends").font(.title3.bold())
                    ForEach(CorrectionMode.allCases.filter { $0 != .measurement || draft.mode == .measurement }) { mode in
                        option(mode.title, icon: mode.icon, selected: draft.mode == mode, suggested: draft.suggestion?.mode == mode) { draft.mode = mode }
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text(draft.metric.scopePrompt).font(.title3.bold())
                        Spacer(minLength: 6)
                        if let ai = draft.suggestion, draft.chosenAnswer?.pickStart != true, ai.start == draft.start, ai.end == draft.end { SuggestedTag() }
                    }
                    if !draft.editing && !(draft.understanding != nil && draft.aiNote == draft.note) {
                        option("Just " + Days.text(draft.anchor), icon: "calendar", selected: draft.start == draft.anchor && draft.end == draft.anchor) {
                            draft.start = draft.anchor; draft.end = draft.anchor
                        }
                        if draft.metric == .sleep {
                            let weekday = Days.calendar.component(.weekday, from: draft.anchor)
                            let friday = Days.add(draft.anchor, (6 - weekday + 7) % 7)
                            option("Through " + Days.text(friday, "EEE, MMM d"), icon: "calendar.badge.clock", selected: friday != draft.anchor && draft.end == friday) {
                                draft.end = friday
                            }
                        } else if draft.metric == .activity {
                            option("One week from " + Days.text(draft.anchor), icon: "calendar.badge.clock",
                                   selected: draft.start == draft.anchor && draft.end == Days.add(draft.anchor, 6)) {
                                draft.start = draft.anchor; draft.end = Days.add(draft.anchor, 6)
                            }
                        }
                    }
                    Toggle("Keep adjusting until I end it", isOn: openEnded).font(.subheadline)
                        .disabled(draft.retainedThrough != nil)
                    DatePicker("Start date", selection: beginning, in: pickerRange, displayedComponents: .date)
                        .font(.subheadline)
                    if draft.end != nil {
                        DatePicker("End date (included)", selection: ending, in: pickerRange, displayedComponents: .date)
                            .font(.subheadline)
                    }
                    Text(draft.appliedEnd.map { "Counts again from " + Days.text(Days.add($0, 1)) + "." } ?? "Until you end it in Memory.")
                        .font(.caption).foregroundStyle(Theme.slate)
                }
            }
            }
            Card(12) {
                Toggle(isOn: $draft.pause) {
                    Label("Pause " + draft.metric.prompt.lowercased(), systemImage: "bell.slash")
                        .font(.subheadline.weight(.medium)).lineLimit(1)
                }
                .tint(Theme.blue)
                .accessibilityHint("Pauses the reminder during these dates")
            }
            if let end = draft.appliedEnd, end < draft.start {
                Text("Choose an end date on or after the start date.").font(.caption).foregroundStyle(Theme.gold)
            } else {
                ScopeTimeline(draft: draft, before: store.ledger, after: store.ledger.adding(draft), showResume: false)
            }
        }
    }

    private func suggestedDates(_ ai: (reason: Reason, mode: CorrectionMode, start: Date, end: Date?), pickStart: Bool) -> String {
        if pickStart { return "Starts before " + Days.text(ai.start) + ", you choose" }
        return ai.end.map { Days.text(ai.start, "EEE, MMM d") + " – " + Days.text($0, "EEE, MMM d") }
            ?? "From " + Days.text(ai.start, "EEE, MMM d") + ", no end set"
    }

    private func suggestionName(_ name: String) -> some View {
        Text(name).font(.subheadline).foregroundStyle(Theme.slate).gridColumnAlignment(.leading)
    }

    private var openEnded: Binding<Bool> {
        Binding(get: { draft.end == nil }, set: { draft.end = $0 ? nil : max(draft.anchor, draft.start) })
    }

    private var ending: Binding<Date> {
        Binding(get: { Days.toPicker(draft.end ?? draft.anchor) }, set: { draft.end = Days.fromPicker($0) })
    }

    private var beginning: Binding<Date> {
        Binding(get: { Days.toPicker(draft.start) }, set: { draft.start = Days.fromPicker($0) })
    }

    private var pickerRange: ClosedRange<Date> { Days.toPicker(Days.first)...Days.toPicker(Days.lastEditable) }

    private func review(saved: Bool) -> some View {
        let before = saved ? original ?? store.ledger : store.ledger
        let after = saved ? store.ledger : store.ledger.adding(draft)
        return VStack(alignment: .leading, spacing: 12) {
            if saved {
                Card(13) {
                    Label("Adjustment saved", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(Theme.green)
                }
                originalRecord
            } else {
                Card {
                    VStack(alignment: .leading, spacing: 7) {
                        let ai = draft.understanding
                        HStack(spacing: 10) {
                            if ai != nil { AIAvatar() }
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Your context").font(.caption.weight(.semibold)).foregroundStyle(Theme.slate)
                                Text(ai?.mode == .measurement ? "Possible measurement issue" : draft.sampleReason.title).font(.headline)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            Spacer(minLength: 6)
                            Badge(ai == nil ? "Rule-based" : AIUnderstanding.label)
                        }
                        // Claude's rationale names its dates, so it shows only while the draft still follows the suggestion.
                        let rationale = draft.followsSuggestion ? draft.claudeSummary : nil
                        if let rationale { Text(rationale).font(.subheadline) }
                        if !draft.note.isEmpty && rationale == nil { Text("“" + draft.note + "”").font(.subheadline).foregroundStyle(Theme.slate) }
                        if draft.suggestion != nil && !draft.followsSuggestion {
                            Label("You set the dates yourself.", systemImage: "slider.horizontal.3").font(.caption).foregroundStyle(Theme.slate)
                        }
                        if let item = before.measurementConflict(draft) {
                            Label("Check the source: the original " + item.metric.measure.lowercased() + " is " + item.shown + ". Your explanation is still yours to edit.", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(Theme.gold)
                        } else if let claimed = ai?.claimedValue, let item = before.on(draft.metric, draft.anchor) {
                            Label("You report " + draft.metric.format(claimed) + "; the recorded " + item.metric.measure.lowercased() + " is " + item.shown + ". The source value stays as recorded.", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(Theme.gold)
                        }
                        if ai != nil, draft.aiNote == draft.note {
                            ClaudeQuestion(draft: $draft) { phase = .scope }
                        }
                        EditExplanationLink { phase = .context }
                    }
                }
                if before.recurring(draft) && !draft.dismissedRecurring {
                    Card {
                        VStack(alignment: .leading, spacing: 7) {
                            Eyebrow(title: "Recurring context")
                            Text("Temporary or part of your routine").font(.headline)
                            Text("You used this context for two earlier periods.")
                                .font(.caption).foregroundStyle(Theme.slate)
                            option("Keep this temporary", icon: "calendar", selected: draft.mode == .exclude) { draft.mode = .exclude }
                            option("Count it in my usual pattern", icon: "chart.line.uptrend.xyaxis", selected: draft.mode == .keep) { draft.mode = .keep }
                            Button("Dismiss check-in") { draft.dismissedRecurring = true }.font(.caption)
                        }
                    }
                }
            }

            ChangePreview(draft: draft, before: before, after: after, part: .summary)
            Card(12) {
                Label(Days.range(draft.start, draft.appliedEnd), systemImage: "calendar").font(.subheadline.weight(.semibold))
                Text(draft.appliedEnd.map { "Counts again from " + Days.text(Days.add($0, 1)) + "." } ?? "Until you end it in Memory.")
                    .font(.caption).foregroundStyle(Theme.slate)
                if !saved {
                    Button("Edit affected dates") { phase = .scope }
                        .buttonStyle(.plain).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
                }
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 12) {
                    Card { ChangePreview(draft: draft, before: before, after: after, part: .details) }
                    ScopeTimeline(draft: draft, before: before, after: after)
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Eyebrow(title: "Saved on this device")
                            Text("Reason, dates and reminder choice. " +
                                 (draft.keepNote && !draft.note.isEmpty ? "Your explanation is saved." : "Your explanation is not saved."))
                                .font(.caption).foregroundStyle(Theme.slate)
                        }
                    }
                }.padding(.top, 8)
            } label: {
                Text("More details").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 4)
            if saved {
                ActionButton(title: "View adjustment", icon: "tray.full", secondary: true) { open(.adjustment(draft.id)) }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 7) {
            switch phase {
            case .context:
                ActionButton(title: "Choose dates", icon: "calendar") {
                    guard draft.hasContext else { return }
                    draft.applyUnderstanding()
                    store.save(draft)
                    showError = false
                    phase = .scope
                }
                .disabled(!draft.hasContext)
                .opacity(draft.hasContext ? 1 : 0.5)
            case .scope:
                if showError, let error = draft.possibleError {
                    Text(error).font(.subheadline).foregroundStyle(Theme.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ActionButton(title: "Review changes", icon: "arrow.right") {
                    guard draft.possibleError == nil else { showError = true; return }
                    store.save(draft)
                    showError = false
                    phase = .review
                }
            case .review:
                ActionButton(title: draft.editing ? "Save adjustment" : "Apply adjustment", icon: "checkmark") {
                    guard draft.possibleError == nil else { phase = .scope; showError = true; return }
                    original = store.ledger
                    store.apply(draft)
                    phase = .applied
                }
            case .applied:
                ActionButton(title: "Back to Home", icon: "chart.bar.xaxis", action: home)
            }
            if phase != .applied { draftActions }
        }
    }

    private var draftActions: some View {
        HStack {
            Button("Save draft & exit") { store.save(draft); close() }
                .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
            Spacer()
            Button("Discard draft", role: .destructive) { confirmDiscard = true }
                .buttonStyle(.plain).font(.caption).foregroundStyle(Theme.slate)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
    }

    private func goBack() { if let previous = phase.previous { phase = previous; showError = false } }
}

private func option(_ title: String, icon: String, selected: Bool, suggested: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack {
            Label(title, systemImage: icon).font(.subheadline.weight(.medium))
            Spacer(minLength: 3)
            if suggested { SuggestedTag(onBlue: selected) }
            if selected { Image(systemName: "checkmark.circle.fill").font(.caption) }
        }.padding(.horizontal, 10).frame(minHeight: 39)
            .foregroundStyle(selected ? .white : Theme.blue)
            .background(selected ? Theme.blue : Theme.mist, in: RoundedRectangle(cornerRadius: 8))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityHint(suggested ? "Suggested by the AI assistant" : "")
}

/// Marks a value Claude chose. It stays on Claude's choice, so a value the person picked themselves has no tag.
struct SuggestedTag: View {
    var onBlue = false
    var body: some View {
        Label("Suggested", systemImage: "sparkles")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(onBlue ? .white : Theme.blue)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(onBlue ? Color.white.opacity(0.2) : Color.white, in: Capsule())
            .accessibilityHidden(true)
    }
}

struct ChangePreview: View {
    var draft: Draft
    var before: Ledger
    var after: Ledger
    /// `.summary`: the numbers that change. `.details`: wording, what stays, coaching. `.all`: both, in one card.
    var part: Part = .all

    enum Part { case all, summary, details }

    var body: some View {
        if part == .details { details } else { Card { VStack(alignment: .leading, spacing: 11) { numbers; if part == .all { Divider(); details } } } }
    }

    private var numbers: some View {
        let was = before.usual(draft.metric)
        let now = after.usual(draft.metric)
        let month = Ledger.windows(draft.anchor, .month)
        let year = Ledger.windows(draft.anchor, .year)
        let monthWindow = Window(start: month.first!.start, end: month.last!.end, label: "")
        let yearWindow = Window(start: year.first!.start, end: year.last!.end, label: "")
        return VStack(alignment: .leading, spacing: 11) {
            Text(draft.metric.stat).font(.headline)
            HStack(spacing: 8) {
                score("Before", draft.metric.format(was.value), "\(was.used) \(draft.metric.units)", false)
                Image(systemName: "arrow.right").font(.caption.bold()).foregroundStyle(Theme.slate)
                score("After", draft.metric.format(now.value), "\(now.used) \(draft.metric.units)", true)
            }
            Divider().padding(.vertical, 2)
            Text("Unusual " + draft.metric.units + " in your trends").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Text("Before").font(.caption.weight(.semibold)).foregroundStyle(Theme.slate).gridColumnAlignment(.center)
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Text("After").font(.caption.weight(.semibold)).foregroundStyle(Theme.slate).gridColumnAlignment(.center)
                }
                countLine(Days.text(draft.anchor, "MMMM"), monthWindow)
                countLine(Days.text(draft.anchor, "yyyy"), yearWindow)
            }
        }
    }

    private var details: some View {
        let relevant = before.records(draft.metric).last { $0.day >= draft.start && $0.day <= (draft.appliedEnd ?? .distantFuture) }
        let sampleDay = max(draft.start, min(before.state.day, draft.appliedEnd ?? before.state.day))
        let reminderBefore = setting(before, sampleDay), reminderAfter = setting(after, sampleDay)
        return VStack(alignment: .leading, spacing: 11) {
            if let log = relevant, before.interpretation(log) != after.interpretation(log) {
                Eyebrow(title: "Interpretation")
                Text(after.interpretation(log)).font(.caption).foregroundStyle(Theme.slate)
            }
            Eyebrow(title: "Kept as is")
            Text(draft.metric.rawName + " stay in your history. Counts use records logged by " + Days.text(before.state.day) + ".")
                .font(.caption).foregroundStyle(Theme.slate)
            Eyebrow(title: "Coaching and reminders")
            Text(after.coaching(draft.metric, day: sampleDay)).font(.caption).foregroundStyle(Theme.slate)
            if reminderBefore != reminderAfter {
                Text(draft.metric.prompt + ": " + reminderBefore + " → " + reminderAfter).font(.caption.weight(.semibold))
            }
        }
    }

    private func score(_ title: String, _ value: String, _ note: String, _ updated: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(updated ? Theme.blue : Theme.slate)
            Text(value).font(.title3.bold()).monospacedDigit().foregroundStyle(updated ? Theme.blue : Theme.ink)
            Text(note).font(.caption2).foregroundStyle(updated ? Theme.blue.opacity(0.8) : Theme.slate)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
            .background(updated ? Theme.mist : Theme.canvas, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(updated ? Theme.blue.opacity(0.55) : Theme.edge, lineWidth: updated ? 1.5 : 1)
            }
    }

    private func countLine(_ name: String, _ window: Window) -> some View {
        let old = before.totals(draft.metric, in: window)
        let new = after.totals(draft.metric, in: window)
        return GridRow {
            Text(name).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
            tally(old)
            Image(systemName: "arrow.right").font(.caption.bold()).foregroundStyle(Theme.slate)
            tally(new)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name + ", unusual \(draft.metric.units) in your trends: \(old.counted) before, \(new.counted) after")
    }

    private func tally(_ stats: TrendCount) -> some View {
        Text(stats.records == 0 ? "—" : "\(stats.counted)")
            .font(.system(.title3, design: .rounded).monospacedDigit().bold())
            .foregroundStyle(stats.tier >= 3 ? .white : Theme.ink)
            .frame(width: 54, height: 36)
            .background(Theme.tierFills[stats.tier], in: RoundedRectangle(cornerRadius: 8))
    }

    private func setting(_ ledger: Ledger, _ day: Date) -> String { ledger.reminder(draft.metric, day) ? "Paused" : "On" }
}

struct ScopeTimeline: View {
    var draft: Draft
    var before: Ledger
    var after: Ledger
    var adjustment: Adjustment? = nil
    /// Off on the dates step, where the date pickers already say when counting resumes.
    var showResume = true

    private var effectiveEnd: Date? { adjustment?.effectiveEnd ?? draft.appliedEnd }
    private var shownEnd: Date { max(draft.start, draft.end ?? effectiveEnd ?? Days.add(max(before.state.day, draft.start), 5)) }

    private var dates: [Date] {
        if draft.metric == .cycle {
            let range = Window(start: draft.start, end: shownEnd, label: "")
            return Set([draft.start, shownEnd] + before.records(.cycle, in: range).map(\.day)).sorted()
        }
        let count = max(0, Days.calendar.dateComponents([.day], from: draft.start, to: shownEnd).day ?? 0)
        return (0...count).map { Days.add(draft.start, $0) }
    }

    var body: some View {
        let all = dates
        let limited = all.count > 18
        let displayed = limited ? Array(all.prefix(9)) + Array(all.suffix(9)) : all
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(title: adjustment?.undone == true ? "Previously selected dates" : "Affected records")
                Text(Days.range(draft.start, effectiveEnd)).font(.headline)
                if adjustment?.undone == true {
                    Text("This adjustment is undone. Only other matching adjustments still apply.").font(.caption).foregroundStyle(Theme.slate)
                }
                strip(displayed)
                if adjustment?.undone != true {
                    let count = all.filter { label($0) == usual }.count
                    let noun = count == 1 ? String(draft.metric.units.dropLast()) : draft.metric.units
                    let resume = showResume ? effectiveEnd.map { " Counts again from " + Days.text(Days.add($0, 1)) + "." } ?? "" : ""
                    let summary = effectiveEnd == nil ? usual + " until you end it." : "\(count) \(noun) " + usual.lowercased() + "." + resume
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.mist).frame(width: 12, height: 12)
                            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.blue.opacity(0.4)) }
                        Text(summary).font(.caption).foregroundStyle(Theme.slate)
                    }
                }
                if limited {
                    Text("Plus \(all.count - displayed.count) dates in between.")
                        .font(.caption2).foregroundStyle(Theme.slate)
                }
            }
        }
    }

    /// What most tiles say, given once above the tiles instead of on every tile.
    private var usual: String { draft.mode == .exclude ? "Set aside" : draft.mode == .keep ? "Counted with a note" : "Flagged" }

    private func label(_ day: Date) -> String {
        let rules = after.adjustments(draft.metric, day)
        if after.on(draft.metric, day) == nil && day <= before.state.day { return "No record" }
        if rules.contains(where: { $0.id != draft.id && $0.mode == .exclude }) { return "Other rule" }
        if rules.contains(where: { $0.mode == .exclude }) { return "Set aside" }
        return draft.mode == .exclude ? "Counts" : usual
    }

    /// One connected strip of days, up to a week per row: day number on top, value below.
    /// Days under this adjustment are tinted; any day that differs is left plain and labelled.
    private func strip(_ days: [Date]) -> some View {
        let perRow = min(7, max(days.count, 1))
        let rows = stride(from: 0, to: days.count, by: perRow).map { Array(days[$0..<min($0 + perRow, days.count)]) }
        return VStack(spacing: 6) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack(spacing: 0) {
                    ForEach(row.indices, id: \.self) { column in
                        cell(row[column], previous: column > 0 ? row[column - 1] : (index > 0 ? rows[index - 1].last : nil))
                            .overlay { Rectangle().strokeBorder(Theme.edge, lineWidth: 0.5) }
                    }
                    if row.count < perRow {
                        ForEach(0..<(perRow - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func cell(_ day: Date, previous: Date?) -> some View {
        let log = after.on(draft.metric, day)
        let note = label(day)
        let tinted = note == usual || note == "Set aside"
        let newMonth = previous.map { Days.calendar.component(.month, from: $0) != Days.calendar.component(.month, from: day) } ?? false
        return VStack(spacing: 2) {
            Text(Days.text(day, newMonth ? "MMM d" : "d")).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(compact(log)).font(.caption2.monospacedDigit()).foregroundStyle(log == nil ? Theme.slate : Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            if note != usual && note != "Set aside" || (draft.mode != .exclude && note == "Set aside") {
                Text(note).font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.green).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 4)
        .background(tinted ? Theme.mist : Theme.canvas)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Days.text(day) + ", " + (log?.shown ?? (day > before.state.day ? "future record" : "no log")) + ", " + note)
    }

    /// Short value for a strip cell: the score, thousands of steps, or the interval in days.
    private func compact(_ log: HealthLog?) -> String {
        guard let log else { return "–" }
        switch draft.metric {
        case .sleep: return "\(log.value)"
        case .activity: return String(format: "%.1fk", Double(log.value) / 1000)
        case .cycle: return "\(log.value)d"
        }
    }
}

/// Claude's follow-up question with the replies Claude offered. Tapping one applies Claude's updated reading.
struct ClaudeQuestion: View {
    @Binding var draft: Draft
    var chooseDates: () -> Void

    var body: some View {
        if let ai = draft.understanding, draft.aiNote == draft.note, let question = ai.followUp {
            if draft.aiSkipped == true {
                HStack(alignment: .firstTextBaseline) {
                    Text("You're editing the adjustment yourself.").font(.caption).foregroundStyle(Theme.slate)
                    Spacer(minLength: 6)
                    Button("Show suggestions") { draft.reopenQuestion(); draft.restoreSuggestion() }.font(.caption.weight(.semibold))
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Label(question, systemImage: "questionmark.bubble").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
                        .padding(.top, 4)
                    if let hint = ai.followUpHint {
                        Text(hint).font(.caption).foregroundStyle(Theme.slate).padding(.leading, 26)
                    }
                    ForEach(ai.options, id: \.answer) { reply in
                        let selected = draft.chosenAnswer == reply
                        Button {
                            guard !selected else { return }
                            draft.choose(reply)
                            if reply.pickStart { chooseDates() }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? Theme.blue : Theme.slate)
                                    .accessibilityHidden(true)
                                Text(reply.label).font(.subheadline.weight(selected ? .semibold : .medium))
                                Spacer(minLength: 6)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 42)
                            .background(selected ? Theme.mist : .clear, in: RoundedRectangle(cornerRadius: 8))
                            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Theme.blue : Theme.edge) }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityHint("The AI assistant updates the dates and handling from this answer")
                    }
                    EditMyselfButton { draft.skipQuestion(); chooseDates() }.padding(.top, 2)
                }
            }
        }
    }
}

/// Hands the decision from the AI suggestion to the person: the manual controls appear below.
struct EditMyselfButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Edit the adjustment myself", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
                .frame(maxWidth: .infinity, minHeight: 40)
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.blue.opacity(0.5)) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Goes back to the explanation step. Styled as a link, so it reads as secondary to the button above.
struct EditExplanationLink: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Edit my explanation", systemImage: "pencil").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
                .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

/// Marks content written by the AI assistant.
struct AIAvatar: View {
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: "sparkles").font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Theme.blue, in: Circle())
            .accessibilityHidden(true)
    }
}
