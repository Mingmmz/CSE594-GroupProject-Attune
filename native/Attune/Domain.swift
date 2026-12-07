import Foundation

enum Days {
    static let zone = TimeZone(secondsFromGMT: 0)!
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    static func make(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    static func add(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }

    static func normalized(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    static var pickerCalendar: Calendar {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        return local
    }

    static func toPicker(_ day: Date, using local: Calendar = pickerCalendar) -> Date {
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = 12
        return local.date(from: parts)!
    }

    static func fromPicker(_ selection: Date, using local: Calendar = pickerCalendar) -> Date {
        let parts = local.dateComponents([.year, .month, .day], from: selection)
        return calendar.date(from: parts)!
    }

    static func text(_ date: Date, _ pattern: String = "MMM d") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = pattern
        return f.string(from: date)
    }

    static func range(_ start: Date, _ end: Date?) -> String {
        guard let end else { return text(start) + " onward" }
        return start == end ? text(start) : text(start) + " – " + text(end)
    }

    static let first = make(2026, 1, 1)
    static let start = make(2026, 10, 29)
    static let last = make(2026, 11, 15)
    static let lastEditable = make(2028, 12, 31)
    static let weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
}

enum Metric: String, Codable, CaseIterable, Identifiable {
    case sleep, activity, cycle
    var id: Self { self }
    var title: String { switch self { case .sleep: "Sleep"; case .activity: "Activity"; case .cycle: "Cycle" } }
    var icon: String { switch self { case .sleep: "bed.double.fill"; case .activity: "figure.walk"; case .cycle: "drop.fill" } }
    var measure: String { switch self { case .sleep: "Sleep score"; case .activity: "Steps"; case .cycle: "Cycle interval" } }
    var stat: String { switch self { case .sleep: "Usual sleep score"; case .activity: "Usual daily steps"; case .cycle: "Usual cycle interval" } }
    var units: String { switch self { case .sleep: "nights"; case .activity: "days"; case .cycle: "intervals" } }
    var rawName: String { switch self { case .sleep: "Sleep score, duration and bedtime"; case .activity: "Recorded steps and goal history"; case .cycle: "Logged period starts and intervals" } }
    var prompt: String { switch self { case .sleep: "Bedtime reminder"; case .activity: "Step goal reminder"; case .cycle: "Cycle reflection reminder" } }
    var scopePrompt: String { switch self { case .sleep: "Affected nights"; case .activity: "Affected days"; case .cycle: "Affected cycle dates" } }
    var options: [Reason] {
        switch self {
        case .sleep: [.deadline, .travel, .care]
        case .activity: [.injury, .travel, .busy]
        case .cycle: [.routine, .stress, .timing]
        }
    }
    var rule: String {
        switch self {
        case .sleep: "A score below 70 counts as unusual."
        case .activity: "Fewer than 6,000 steps counts as unusual. Your daily goal is 8,000 steps."
        case .cycle: "An interval outside 26–32 days counts as unusual. This is not a clinical threshold."
        }
    }
    func unusual(_ value: Int) -> Bool {
        switch self { case .sleep: value < 70; case .activity: value < 6000; case .cycle: !(26...32).contains(value) }
    }
    func format(_ value: Int?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.locale(Locale(identifier: "en_US"))) + (self == .activity ? " steps" : self == .cycle ? " days" : "")
    }
}

enum Reason: String, Codable, CaseIterable, Identifiable {
    case deadline, travel, care, injury, busy, routine, stress, timing, other
    var id: Self { self }
    var title: String {
        switch self {
        case .deadline: "Work deadline"; case .travel: "Travel"; case .care: "Caregiving"; case .injury: "Injury recovery"
        case .busy: "Busy schedule"; case .routine: "Routine change"; case .stress: "Stressful period"; case .timing: "One-off cycle change"; case .other: "Personal context"
        }
    }
    var example: String {
        switch self {
        case .deadline: "I’ve been staying up late to meet a Friday deadline."
        case .travel: "Travel temporarily changed my routine."
        case .care: "I was up during the night caring for someone."
        case .injury: "I’m recovering from a leg injury and walking less than usual."
        case .busy: "An unusually busy week changed when I could walk."
        case .routine: "My routine changed around the time of this period."
        case .stress: "I had an unusually stressful period and want to note the timing."
        case .timing: "I noticed a one-off timing change and want to see if it repeats."
        case .other: ""
        }
    }
    var suggestion: String {
        switch self {
        case .deadline: "If helpful, revisit your usual bedtime when the deadline passes."
        case .travel, .busy: "Review your usual pattern again when your schedule settles."
        case .care: "Revisit your evening routine when it is practical for you."
        case .injury: "Review your activity in the context of recovery. You can skip prompts to make up missed steps."
        case .routine, .stress, .timing: "Keep the logged dates and compare future entries. A note alone cannot establish a cause."
        case .other: "Review which records fit your usual pattern again at your next check-in."
        }
    }
    var keywords: [String] {
        switch self {
        case .deadline: ["deadline", "project", "exam", "assignment"]; case .travel: ["travel", "flight", "jet lag"]
        case .care: ["caring", "caregiv"]; case .injury: ["injur", "sprain", "recover", "ankle"]; case .busy: ["busy", "overtime"]
        case .routine: ["routine", "travel", "schedule"]; case .stress: ["stress"]; case .timing: ["timing", "one-off"]; case .other: []
        }
    }
}

enum CorrectionMode: String, Codable, CaseIterable, Identifiable {
    case exclude, keep, measurement
    var id: Self { self }
    var title: String {
        switch self { case .exclude: "Don’t count in trends"; case .keep: "Count it, add a note"; case .measurement: "Flag a measurement" }
    }
    var short: String {
        switch self { case .exclude: "Set aside"; case .keep: "Counts with context"; case .measurement: "Measurement flagged" }
    }
    var detail: String {
        switch self {
        case .exclude: "Keep the log and set its value aside from the usual estimate and trend count."
        case .keep: "Keep counting the value and attach your context."
        case .measurement: "Keep the original source value and flag a possible mismatch for review."
        }
    }
    var icon: String {
        switch self { case .exclude: "line.3.horizontal.decrease.circle"; case .keep: "text.bubble"; case .measurement: "flag" }
    }
}

struct HealthLog: Identifiable, Equatable {
    var metric: Metric
    var day: Date
    var value: Int
    var note: String? = nil
    var sleepDuration: String? = nil
    var id: String { metric.rawValue + "-" + Days.text(day, "yyyy-MM-dd") }
    var unusual: Bool { metric.unusual(value) }
    var shown: String { metric.format(value) + (metric == .sleep ? " / 100" : "") }
}

enum DemoData {
    static let logs: [HealthLog] = {
        let total = Days.calendar.dateComponents([.day], from: Days.first, to: Days.last).day!
        var logs: [HealthLog] = []
        for index in 0...total {
            let day = Days.add(Days.first, index)
            // Deliberately leave a few missing dates. Empty cells are distinct from zero.
            if index % 47 == 12 && day < Days.make(2026, 10, 1) { continue }
            let dayOfMonth = Days.calendar.component(.day, from: day)
            let month = Days.calendar.component(.month, from: day)
            let sleep = 77 + (index * 11 % 13)
            let steps = 7750 + (index * 347 % 2100)
            let sleepDip = ((index * 17 + month) % (month == 4 || month == 8 ? 8 : 15)) < 2
            let stepDip = ((index * 7 + month) % (month == 6 || month == 10 ? 11 : 21)) < 2
            var score = sleepDip ? 60 + index % 9 : sleep
            var stepCount = stepDip ? 3700 + index * 219 % 2100 : steps
            if month == 10 && (26...30).contains(dayOfMonth) {
                score = [68, 66, 64, 62, 60][dayOfMonth - 26]
                stepCount = [5100, 4500, 3800, 3200, 3150][dayOfMonth - 26]
            }
            if Scores.recovery.contains(day) { score = 80; stepCount = 7680 }
            let sleepDuration = day == Days.start ? "5 hr 02 min" : nil
            let sleepNote = sleepDuration.map { "\($0), 2:10 a.m. bedtime, 1 interruption, 21% deep sleep" }
                ?? (day == Days.add(Days.start, 1) ? "Separate signal: resting heart rate above your usual range." : nil)
            logs.append(HealthLog(metric: .sleep, day: day, value: score, note: sleepNote, sleepDuration: sleepDuration))
            logs.append(HealthLog(metric: .activity, day: day, value: stepCount))
        }
        let starts: [(Int, Int, Int)] = [(1, 9, 29), (2, 7, 29), (3, 7, 28), (4, 5, 29), (5, 10, 35),
            (6, 8, 29), (7, 7, 29), (8, 5, 29), (9, 3, 29), (10, 2, 29), (10, 24, 22), (11, 13, 20)]
        for (month, day, interval) in starts { logs.append(HealthLog(metric: .cycle, day: Days.make(2026, month, day), value: interval)) }
        return logs.sorted { $0.day < $1.day }
    }()

    private enum Scores {
        static let recovery: Set<Date> = [Days.make(2026, 10, 31), Days.make(2026, 11, 1), Days.make(2026, 11, 2)]
    }
}

struct Draft: Identifiable, Codable, Equatable {
    var id = UUID()
    var metric: Metric
    var anchor: Date
    var mode: CorrectionMode = .exclude
    var reason: Reason? = nil
    var note = ""
    var noteIsPreset: Bool? = nil
    var start: Date
    var end: Date?
    var keepNote = false
    var pause = false
    var askAgain = true
    var dismissedRecurring = false
    var editing = false
    var retainedThrough: Date? = nil
    /// The explanation Claude's suggestion was last applied for, so returning to a screen never overwrites later edits.
    var aiNote: String? = nil
    /// The reply the person tapped for Claude's follow-up question, if any.
    var aiAnswer: String? = nil
    /// The person chose to set dates themselves instead of answering Claude's question.
    var aiSkipped: Bool? = nil

    var sampleReason: Reason {
        if let reason, reason != .other { return reason }
        return metric.options.first { r in r.keywords.contains { note.localizedCaseInsensitiveContains($0) } } ?? .other
    }

    var hasContext: Bool { (reason != nil && reason != .other) || !explanation.isEmpty }

    var explanation: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    mutating func editExplanation(_ text: String) {
        guard text != note else { return }
        note = text
        noteIsPreset = false
    }

    /// Preset text follows the selection. Older drafts infer its source from the exact example.
    mutating func toggleReason(_ choice: Reason) {
        let hasPresetText = noteIsPreset ?? (reason.map { note == $0.example } ?? false)
        if reason == choice {
            reason = nil
            if hasPresetText {
                note = ""
                noteIsPreset = false
                keepNote = false
            }
        } else {
            reason = choice
            if explanation.isEmpty || hasPresetText {
                note = choice.example
                noteIsPreset = true
            } else {
                noteIsPreset = false
            }
        }
    }

    /// Claude's reading of this exact explanation for this record, if there is one.
    var understanding: AIUnderstanding? { AIUnderstanding.lookup(metric, anchor, note) }

    /// The tapped reply, when it still belongs to the current explanation.
    var chosenAnswer: AIAnswer? {
        guard let aiAnswer else { return nil }
        return understanding?.options.first { $0.answer == aiAnswer }
    }

    /// Claude's latest reading: after the person's reply if they gave one, otherwise of the explanation alone.
    var claudeSummary: String? { chosenAnswer.flatMap { $0.pickStart ? nil : $0.summary } ?? understanding?.summary }

    /// What Claude currently suggests (after the person's reply, if any), while it still belongs to the current explanation.
    var suggestion: (reason: Reason, mode: CorrectionMode, start: Date, end: Date?)? {
        guard aiNote == note, let ai = understanding else { return nil }
        if let reply = chosenAnswer { return (reply.reason, reply.mode, reply.start, reply.end) }
        return (ai.reason, ai.mode, ai.start, ai.end)
    }

    /// Claude's follow-up question while it is still unanswered for the current explanation.
    var openQuestion: String? {
        guard aiNote == note, chosenAnswer == nil, aiSkipped != true else { return nil }
        return understanding?.followUp
    }

    /// Pre-fills reason, mode and dates from Claude's suggestion once per explanation. Returns whether it did.
    @discardableResult
    mutating func applyUnderstanding() -> Bool {
        guard !editing, let ai = understanding, aiNote != note else { return false }
        reason = ai.reason; mode = ai.mode; start = ai.start; end = ai.end; aiNote = note
        aiAnswer = nil; aiSkipped = nil
        return true
    }

    /// Applies Claude's updated reading after the person taps one of its replies.
    mutating func choose(_ reply: AIAnswer) {
        guard aiNote == note, understanding?.options.contains(reply) == true else { return }
        reason = reply.reason; mode = reply.mode; start = reply.start; end = reply.end
        aiAnswer = reply.answer; aiSkipped = nil
    }

    /// Whether the draft still has exactly Claude's suggested dates and handling, so Claude's rationale still describes it.
    var followsSuggestion: Bool {
        guard let ai = suggestion, aiSkipped != true else { return false }
        return ai.start == start && ai.end == end && ai.mode == mode
    }

    /// Puts Claude's current suggestion back after the person returns from adjusting it themselves.
    mutating func restoreSuggestion() {
        guard let ai = suggestion else { return }
        reason = ai.reason; mode = ai.mode; start = ai.start; end = ai.end
    }

    /// The person sets the dates themselves; Claude's question is put away and nothing else changes.
    mutating func skipQuestion() { aiAnswer = nil; aiSkipped = true }

    /// Shows Claude's question again so the person can pick a different reply. Current values stay until they do.
    mutating func reopenQuestion() { aiAnswer = nil; aiSkipped = nil }

    var appliedEnd: Date? {
        if let retainedThrough { return min(end ?? retainedThrough, retainedThrough) }
        return end
    }

    var possibleError: String? {
        if let end, end < start { return "Choose an end date on or after the start date." }
        if let retainedThrough, start > retainedThrough { return "Choose a start on or before the existing end date." }
        if !(start <= anchor && (appliedEnd ?? Days.lastEditable) >= anchor) && !editing {
            return "Include the selected record or return to the summary and choose a different record."
        }
        if reason == nil && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Choose an example or add an explanation to continue." }
        return nil
    }
}

/// One reply Claude offered for its own follow-up question, and Claude's updated reading after the person gives it.
struct AIAnswer: Equatable {
    var label: String
    var answer: String
    var reason: Reason
    var mode: CorrectionMode
    var summary: String
    var start: Date
    var end: Date?
    /// A reply the app adds itself: it keeps Claude's reading and sends the person to choose an earlier start.
    var pickStart = false
}

/// Real Claude Opus 5.5 output (effort low, structured JSON), generated once on 2026-12-02 and stored here so the
/// demo runs offline. The app looks up an exact explanation for a given record; anything else uses the keyword fallback.
/// The three Oct 29 sleep examples were regenerated on 2026-12-07 with the recent sleep scores in the prompt: for them,
/// `summary` holds Claude's one-sentence rationale linking what the person said to their data (rationale.json, round 4).
/// Claude Opus 5.5 answers to the Ask Attune questions, generated in advance from the same facts the app shows.
/// An answer applies only on the same day with exactly the same adjustments for that metric; otherwise Ask Attune uses its rule-based text.
struct AskAnswer: Equatable {
    var metric: Metric
    var day: Date
    var signature: String
    var question: Int
    var text: String

    static let questions = ["What stands out this month?", "How do my adjustments change things?", "What could I try next?"]

    /// Matches a typed question to a metric and to one of the three prepared questions by keywords. Nothing is sent anywhere.
    static func match(_ text: String) -> (metric: Metric?, question: Int?) {
        let words = text.lowercased()
        func has(_ keys: [String]) -> Bool { keys.contains { words.contains($0) } }
        let metric: Metric? = has(["sleep", "bed", "night", "tired", "rest"]) ? .sleep
            : has(["step", "walk", "activ", "exercise", "move"]) ? .activity
            : has(["cycle", "period", "interval"]) ? .cycle : nil
        let question: Int? = has(["adjust", "set aside", "exclude", "context", "count", "usual", "average", "change"]) ? 1
            : has(["try", "next", "should", "improve", "help", "tip", "advice", "better"]) ? 2
            : has(["stand", "month", "why", "unusual", "low", "pattern", "trend", "happen", "wrong", "notice"]) ? 0 : nil
        return (metric, question)
    }

    static func signature(_ ledger: Ledger, _ metric: Metric) -> String {
        ledger.state.adjustments.filter { $0.metric == metric && !$0.undone }
            .map { [$0.reason.rawValue, $0.mode.rawValue, Days.text($0.start, "yyyy-MM-dd"), $0.effectiveEnd.map { Days.text($0, "yyyy-MM-dd") } ?? "open"].joined(separator: "/") }
            .sorted().joined(separator: ";")
    }

    static func lookup(_ ledger: Ledger, _ metric: Metric, _ question: Int) -> Self? {
        let wanted = signature(ledger, metric)
        return pregenerated.first { $0.metric == metric && $0.day == ledger.state.day && $0.signature == wanted && $0.question == question }
    }

    static let pregenerated: [AskAnswer] = [
        // ASK-ANSWERS: claude-opus-5-5, generated 2026-12-02
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "", question: 0,
                  text: "Your last four nights have each scored below 70, sliding from 68 on Oct 26 to 62 today, below your usual 78. That's 5 of October's 8 unusual nights in the past week. If something specific has been going on, adding a note to those records can keep your trend meaningful."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "", question: 1,
                  text: "You haven't made any adjustments, so all 8 unusual October nights and 52 for 2026 still count, and your usual score stays 78 from 30 nights. Setting a night aside would keep it in your history but leave it out of your usual score and trends. Choosing \"count it, add a note\" keeps it counted and adds context."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "", question: 2,
                  text: "Your sleep score has slipped below 70 for four nights running, from 68 on Oct 26 to 62 today, against your usual 78. If something specific happened, like travel or illness, you could add a note to those nights so your trend keeps that context. Otherwise, a steady bedtime this week may help."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-30", question: 0,
                  text: "This month you had 8 unusual sleep nights, but 4 of them, Oct 26 to 29, are set aside for your work deadline, so 4 still count. Without those nights your usual score is 80, versus 78 with them. Scores have dipped each night since Oct 26, from 68 to 62."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-30", question: 1,
                  text: "Your Work deadline adjustment sets aside Oct 26 to Oct 29, so your usual sleep score is 80 from 26 nights instead of 78 from 30. October now counts 4 unusual nights instead of 8. Those four records still stay in your history, just left out of trends."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 0,
                  text: "This month you've had 8 unusual nights, and the last four in a row slipped steadily from 68 on Oct 26 to 62 on Oct 29. Tonight's 62 is set aside for travel, so 7 still count and your usual score holds at 78. A wind-down routine while traveling might help."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 1,
                  text: "Your Travel adjustment sets aside tonight's score of 62 from Oct 29 onward, so your usual sleep score stays at 78, now from 29 nights instead of 30. It also drops your counted unusual records to 7 for October and 51 for 2026, while the original record stays in your history."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 2,
                  text: "Your last four nights were all below 70, and tonight's 62 is set aside for travel, so your usual score stays at 78. While you're away, you could try keeping a consistent bedtime and adding a quick note each morning about anything travel-related that affected your sleep."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/open", question: 0,
                  text: "October has 8 unusual sleep nights in your original logs, with a run of low scores from Oct 26 to Oct 29, ending at 62. Because of your caregiving adjustment, tonight's record is set aside, so 7 still count and your usual score stays at 78. Adding notes to the earlier low nights could keep that context too."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/open", question: 1,
                  text: "Your Caregiving adjustment sets aside tonight's record, Oct 29 at 62, so your usual sleep score stays 78, now from 29 nights instead of 30. October's unusual count drops from 8 to 7, and 2026's from 52 to 51, while the original record stays in your history."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/open", question: 2,
                  text: "Your scores have dipped below 70 for four nights running, and tonight's 62 is set aside for caregiving, so your usual score stays at 78. You could add a short note on each caregiving night about wake-ups or bedtime changes. Over time those notes may show which nights hit your sleep hardest."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/open", question: 0,
                  text: "October had 8 unusual sleep nights, and 4 of those, Oct 26 to 29, are set aside under your Travel adjustment, so 4 still count. With those travel nights left out, your usual sleep score is 80 instead of 78. Oct 23, at 67, is the one unusual night before your trip."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/open", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 through Oct 29, so your usual sleep score is 80 from 26 nights instead of 78 from 30. October now counts 4 unusual nights instead of 8, and 2026 counts 48 instead of 52. Those four nights still stay in your history."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/open", question: 0,
                  text: "This October had 8 unusual sleep records, and 4 of them, Oct 26 through 29, are set aside for caregiving, so 4 still count. Your usual score is 80 with those nights left out, or 78 without adjustments. Outside that stretch, Oct 23 at 67 was your only other recent low night."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/open", question: 1,
                  text: "Your caregiving adjustment sets aside the four nights from Oct 26 onward, so your usual sleep score is 80 from 26 nights instead of 78 from 30. October unusual records drop from 8 to 4 still counted, and 2026 from 52 to 48. Those original records stay in your history unchanged."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "", question: 0,
                  text: "This month has 8 unusual days so far, and the last four in a row have dropped steadily, from 5,100 steps on Oct 26 to 3,200 today, well below your usual 7,661. If something like travel or a busy stretch explains it, adding a note will help keep your trends meaningful."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "", question: 1,
                  text: "You haven't made any adjustments, so all 8 unusual October records and all 43 from 2026 still count toward your usual 7,661 steps. Setting aside a record, like your 3,200 steps today, would keep it in your history but leave it out of that usual value and your trends."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "", question: 2,
                  text: "Your last four days have been under 6,000 steps, dropping from 5,100 on Oct 26 to 3,200 today, below your usual 7,661. If something like illness, travel or weather explains it, you could count these days and add a note. Otherwise, a short walk could help nudge you back toward 8,000."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-29/open", question: 0,
                  text: "October has 8 unusual days below 6,000 steps, with a run of four from Oct 26 to today, dropping from 5,100 to 3,200 steps. Today is set aside for injury recovery, so your usual daily steps sit at 7,814 instead of 7,661. If Oct 26 to 28 were also recovery days, you could add a note to them."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-29/open", question: 1,
                  text: "Your injury recovery adjustment sets aside today's 3,200 steps, so your usual daily steps read 7,814 from 29 days instead of 7,661 from 30 days. It also drops October's counted unusual records from 8 to 7, while the original record stays in your history."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 0,
                  text: "October has 8 unusual days in your original logs, with four in a row from Oct 26 to Oct 29, each lower than the last. Today's 3,200 steps is set aside for travel, so your usual is now 7,814 steps from 29 days, just under your 8,000 goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 1,
                  text: "Your travel adjustment sets aside today's 3,200 steps, so your usual daily steps read 7,814 from 29 days instead of 7,661 from 30. October now counts 7 unusual records instead of 8, and 2026 counts 42 instead of 43. Today's original record stays in your history."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 0,
                  text: "This month had 8 unusual days, and 4 of them, Oct 26 to 29, are set aside under your busy schedule adjustment, so 4 still count. Without them your usual is 8,201 steps, above your 8,000 goal. Those set-aside days stay in your history, just outside the trend."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 1,
                  text: "Your Busy schedule adjustment sets aside Oct 26 to 29, so your usual daily steps read 8,201 from 26 days instead of 7,661 from 30. October now counts 4 unusual records instead of 8, though all original records stay in your history."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "", question: 0,
                  text: "Your October 24 cycle came after 22 days, shorter than your usual 28 and outside the 26–32 day range, while your previous five were each 29 days. It's still counted in your trends. If you know something that might explain it, you could keep it counted and add a note for context."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "", question: 1,
                  text: "You haven't made any adjustments, so all your records count as logged, including the 22-day interval on Oct 24. If you set that one aside, it would stay in your history but leave your usual 28-day value and October's unusual count. Choosing \"Count it, add a note\" would keep it counted with context."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "", question: 2,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your usual 28, and it's still counted since you haven't made any adjustments. You could add a note with anything that stood out around then, or set it aside so it stays in your history without shifting your usual interval and trends."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-24", question: 0,
                  text: "This month's standout is your Oct 24 cycle at 22 days, which is outside the 26 to 32 day range. You set it aside as a routine change, so it stays in your history but isn't counted, and your usual interval is 29 days from 5 intervals."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-24", question: 1,
                  text: "Your Oct 24 interval of 22 days is set aside as a routine change, so your usual cycle interval is 29 days from 5 intervals instead of 28 days from 6. October now has 0 unusual records still counted, and 2026 has 1. The original record stays in your history."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 0,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your usual 28 and outside the 26–32 day range, so it's flagged as unusual. You added a note about a stressful period and chose to keep it counted, so it still shapes your trends with that context attached."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 1,
                  text: "Your Oct 24 cycle of 22 days now carries a \"Stressful period\" note, but it's still counted, so October keeps 1 unusual record and 2026 keeps 2. Your usual interval stays at 28 days from 6 intervals, and the original log is unchanged."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 0,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your steady run of 29-day intervals since June. You marked it as a one-off change and chose to count it with a note, so it still shows as unusual this month, and your usual interval stays at 28 days."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 1,
                  text: "Your one adjustment marks the 22-day interval on Oct 24 as a one-off cycle change, but you chose to count it with a note, so it still counts. Your usual interval stays at 28 days from 6 intervals, and October still shows 1 unusual record, with 2 so far in 2026. Your original logs are unchanged."),
        // ASK-ANSWERS round 3: claude-opus-5-5, generated 2026-12-07. Every chip and follow-up reply state; the tips question (2)
        // for adjusted states uses the person's context (reason, explanation, reply). Two cycle answers hand-edited ("stays" -> "is now").
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-30", question: 2,
                  text: "Since your deadline wraps up Friday, try setting a firm stop time for work tonight so you can wind down before bed. After Friday, check that your adjustment ends on October 30 as planned, and add a note if your sleep takes a few nights to settle back."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-28/2026-10-30", question: 0,
                  text: "This October has 8 unusual nights, with 6 still counted after setting aside Oct 28 and 29 for your work deadline. Since the late nights began Oct 28, the low scores on Oct 23, 26 and 27 came before them and still count, so it may be worth noting what was different those nights."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-28/2026-10-30", question: 1,
                  text: "Your work deadline adjustment sets aside Oct 28 and 29 (scores 64 and 62), so your usual sleep score is 79 from 28 nights instead of 78 from 30. October now counts 6 unusual nights instead of 8, and both nights stay in your history."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-28/2026-10-30", question: 2,
                  text: "Since the deadline ends Friday, you could plan a wind-down the night after it to get back to your usual bedtime. Because the late nights started Oct 28, consider adding a note to Oct 26 and 27 about what else was going on, and let the set-aside end on Oct 30 as planned."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-29/2026-10-29", question: 0,
                  text: "Your sleep scores dipped below 70 on Oct 26, 27 and 28, and tonight's 62 is set aside for your work deadline, so your usual score stays at 78. Since you said tonight was the only late night, the earlier dip may be worth a note of its own if something else was going on."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-29/2026-10-29", question: 1,
                  text: "Your one adjustment sets aside tonight's score of 62 for the work deadline, so your usual sleep score stays 78, now from 29 nights instead of 30. October's unusual records drop from 8 to 7 counted, and the 2026 count from 52 to 51, while the original record stays in your history."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-29/2026-10-29", question: 2,
                  text: "Since the deadline ends Friday, you could plan a fixed wind-down time tonight and tomorrow so late work doesn't stretch further. You might also add a note to Oct 26 to 28 if something else was going on, and review whether to keep the Oct 29 adjustment once the deadline passes."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/open", question: 2,
                  text: "Since travel has shifted your routine, try keeping a familiar wind-down habit and a steady bedtime wherever you are, even if the time zone or schedule differs. Once you're home and settled, consider ending the travel adjustment so your trends reflect your usual nights again."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-29", question: 0,
                  text: "Four of your eight unusual October nights fall in your Oct 26 to Oct 29 travel stretch, which is set aside, so your usual score is 80 rather than 78. Outside travel, only Oct 23 dipped below 70. Since you're home tomorrow, the next few nights will show whether your routine settles back in."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-29", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 to Oct 29, so those four low nights stay in your history but aren't counted. That lifts your usual sleep score from 78 across 30 nights to 80 across 26, and leaves 4 of October's 8 unusual nights counted. Since you're home tomorrow, new nights will count normally again."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-29", question: 2,
                  text: "Since you're home tomorrow, you could end the travel adjustment after tonight so your first nights back count normally again. Once home, try returning to your usual bedtime and wake time right away, and add a quick note if the first night back still feels off."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-11-01", question: 0,
                  text: "Your October has 8 unusual nights, but 4 of them (Oct 26 to 29) fall within your travel adjustment, so only 4 still count and your usual score is 80 rather than 78. Those travel nights stay in your history, and the set-aside ends after Sunday, Nov 1, when you expect your routine back."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-11-01", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 to Nov 1, so the four low nights so far stay in your history but aren't counted. That keeps your usual sleep score at 80 from 26 nights instead of 78 from 30, and October's counted unusual records drop from 8 to 4."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-11-01", question: 2,
                  text: "While you're away, try keeping a consistent bedtime and wake time where you can, and jot a quick note on nights that feel especially off. Your adjustment ends after Sunday, Nov 1, so check that week's scores to see whether your routine has settled back before extending it."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/open", question: 2,
                  text: "Since you're up at night caregiving, a short nap or a slightly earlier bedtime when someone else can cover could ease the strain. Your caregiving adjustment is still open from Oct 26, so you might jot down which nights you were up and end it once your nights settle."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/2026-10-29", question: 0,
                  text: "This October you've had 8 unusual nights, with scores sliding from 68 on Oct 26 to 62 tonight. Since caregiving was only tonight, the earlier dip from Oct 26 to Oct 28 is still counted. Tonight's 62 is set aside, so your usual score stays at 78 from 29 nights."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/2026-10-29", question: 1,
                  text: "Your Caregiving adjustment sets aside only tonight's score of 62 on Oct 29, so it stays in your history but isn't counted. Your usual score stays 78, now from 29 nights instead of 30, and October's counted unusual records drop from 8 to 7. The lower scores on Oct 26 to 28 still count."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-29/2026-10-29", question: 2,
                  text: "Since the caregiving was just tonight, keeping only Oct 29 set aside fits, and the earlier dips from Oct 26 to 28 stay counted. You could add a short note to those nights if something else was going on, and try an earlier wind-down or a short rest tomorrow to catch up."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-29/open", question: 2,
                  text: "Since your leg injury is keeping your steps low, you could extend the injury recovery adjustment back to Oct 26, when the dip seems to have started, so those days don't skew your trends. You might also jot a short note when you're back to normal walking, then end the adjustment."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/open", question: 0,
                  text: "Since Monday, Oct 26, your steps have dropped each day, from 5,100 to 3,200, and those four days are set aside for your injury recovery. That keeps your usual at 8,201 steps instead of 7,661, and leaves 4 of October's 8 unusual records counted. Before Monday, most days were at or above your 8,000-step goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/open", question: 1,
                  text: "Your injury recovery adjustment sets aside Oct 26 through today, so your usual daily steps read 8,201 from 26 days instead of 7,661 from 30. October now counts 4 unusual records instead of 8, and those days stay in your history. Since you're unsure how long recovery will last, you can update the end date later."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/open", question: 2,
                  text: "Since you're not sure how long recovery will last, you could keep the Injury recovery adjustment open and check in weekly, ending it once your steps feel steady again. A quick note on days that feel better or harder can also help you see how your recovery is going when you look back."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/open", question: 0,
                  text: "October had 8 unusual days in your original logs, but only 2 still count because your injury recovery adjustment sets aside everything from Oct 15 onward. Your steps have dropped each day since Oct 25, reaching 3,200 today. Those records stay in your history, so your usual 8,219 steps reflects pre-injury days."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/open", question: 1,
                  text: "Your injury recovery adjustment sets aside every record from Oct 15 onward, so your usual daily steps read 8,219 from 15 days instead of 7,661 from 30 days. October now counts 2 unusual records instead of 8, and 2026 counts 37 instead of 43. All originals stay in your history."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/open", question: 2,
                  text: "Since you expect a few more weeks of recovery, keep the injury adjustment in place and plan to end it once you're walking normally again, so your trends reflect your usual activity. Adding a short note on days that feel different, like a check-up or a first longer walk, can help you see your progress later."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 2,
                  text: "While you're traveling, short walks between plans, like exploring on foot or taking stairs, can fit steps into a changed routine. Your travel adjustment runs from Oct 29 onward with no end date, so consider ending it once you're home so your usual pattern counts again."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/2026-11-01", question: 0,
                  text: "This October has 8 unusual days, with a run of low days from Oct 26 to Oct 28 just before your trip. Today's 3,200 steps is set aside for travel, so your usual stays at 7,814 steps. Through Nov 1, an easy walk around where you're staying could help."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/2026-11-01", question: 1,
                  text: "Your travel adjustment sets aside Oct 29 through Nov 1, so today's 3,200 steps stays in your history but leaves your usual count, which is now 7,814 steps from 29 days instead of 7,661 from 30. October keeps 7 of 8 unusual records counted, and 2026 keeps 42 of 43."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/2026-11-01", question: 2,
                  text: "Since your trip runs through Sunday, November 1, you could fit in short walks around travel moments, like exploring on foot or pacing during waits. When you're back, let the adjustment end as planned, and if Oct 26 to 28 were also travel-related, consider adding a note to those days."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-30", question: 0,
                  text: "This month had 8 unusual days, but 4 of them fall in your Oct 26 to Oct 30 trip, so they're set aside and 4 still count. With those travel days left out, your usual is 8,201 steps, above your 8,000 goal, and the days just before your trip were mostly strong."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-30", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 to Oct 30, so your usual daily steps read 8,201 from 26 days instead of 7,661 from 30 days. October now counts 4 unusual records instead of 8. Those four low days stay in your history, just left out of trends."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-30", question: 2,
                  text: "Since your trip ends Friday, October 30, your travel adjustment already covers it, so you can let it end then and your usual routine will count again from Saturday. Meanwhile, a short walk around wherever you're staying, or taking stairs during travel days, could add a few steps without much planning."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 2,
                  text: "Since your busy week changed when you could walk, a short walk tucked into a natural gap, like before your first commitment or after your last, might fit better than a long one. Your adjustment ends Sunday, November 1, so let it lapse then unless the busy stretch runs longer."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-24", question: 2,
                  text: "Since your routine changed around this period, a quick note on what shifted, like sleep, travel or schedule, can make the Oct 24 record easier to understand later. Once your routine settles, check whether your next interval lands back near your usual 29 days before deciding whether to keep this record set aside."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/keep/2026-10-24/2026-10-24", question: 0,
                  text: "Your Oct 24 cycle was 22 days, shorter than your recent run of 29-day cycles and the only unusual record this October. As you asked, it stays counted in your pattern with a note that your routine changed, and your usual interval is still 28 days."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/keep/2026-10-24/2026-10-24", question: 1,
                  text: "Your one adjustment keeps the 22-day cycle on Oct 24 counted, with a note that your routine changed around then. Because nothing was set aside, your usual interval stays at 28 days from 6 intervals, and October still shows 1 unusual record, with 2 for 2026. Your original logs are unchanged."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/keep/2026-10-24/2026-10-24", question: 2,
                  text: "Since your routine changed around this period, jotting a short note about what shifted, like sleep or work hours, can make your next cycle easier to read. Keeping your note on the Oct 24 cycle as is works well, and you can revisit it once your next period arrives."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/open", question: 0,
                  text: "This month your Oct 24 cycle came at 22 days, shorter than your usual range, and it's set aside because of your routine change, so your usual interval is now 29 days instead of 28. Since your routine change is ongoing, the adjustment covers Oct 24 onward, so later cycles will also be left out of trends."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/open", question: 1,
                  text: "Your routine-change adjustment sets aside the 22-day cycle from Oct 24, so your usual interval is 29 days from 5 intervals instead of 28 days from 6. Because it runs from Oct 24 onward, later cycles will also be left out while your routine change continues. Your original records stay unchanged in your history."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/open", question: 2,
                  text: "Since your routine change is still ongoing, try jotting a short note about what shifted, like sleep or schedule, so later cycles have context. Once your routine settles, consider ending the Oct 24 onward adjustment so new cycles count toward your usual pattern again."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 2,
                  text: "Since you noted the Oct 24 cycle fell during a stressful stretch, a short note on when the stress started and eased could help you spot patterns later. Keeping your logging routine steady through busy weeks also helps, and you can keep this record counted with its note as you have it."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-24", question: 0,
                  text: "This month your Oct 24 cycle came in at 22 days, shorter than your usual range, and you noted it was a stressful time. It stays in your history but is set aside, so your usual interval is 29 days from 5 intervals instead of 28 days, and no October records count as unusual."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-24", question: 1,
                  text: "Setting aside your 22-day cycle from Oct 24 moves your usual interval to 29 days from 5 intervals, instead of 28 days from 6. October now has no unusual records counted, and 2026 has 1 instead of 2. The original Oct 24 record stays in your history, labeled as a stressful period."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-24", question: 2,
                  text: "Since you've set aside the Oct 24 cycle for your stressful period, you could add a short note now about what was going on, while it's fresh. When your next cycle arrives, check whether it's back near your usual 29 days, and if it's unusual again, consider counting it with a note instead."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/open", question: 0,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your usual range, and it's set aside under your stressful-period adjustment, so your usual interval is now 29 days instead of 28. Since the adjustment covers Oct 24 onward and your stress is ongoing, you might add a quick note on how you're feeling as new cycles come in."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/open", question: 1,
                  text: "Your stressful-period adjustment sets aside the 22-day cycle from Oct 24, so your usual interval is 29 days from 5 intervals instead of 28 days from 6, and October has no unusual records still counted. Because it runs from Oct 24 onward, cycles you log during this ongoing stress will also be set aside, though they stay in your history."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/open", question: 2,
                  text: "Since the stress is still ongoing, you could add a short note to each new cycle about how that period felt, so later records keep their context. Your adjustment runs from Oct 24 with no end date, so consider ending it once things settle, letting your usual pattern rebuild from typical cycles."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 2,
                  text: "Since you want to see whether the shorter Oct 24 cycle repeats, keep logging your next start date as usual and compare it with your 28-day usual interval. You could also add a short note about anything different around that time, then revisit the adjustment after a cycle or two."),
        // ASK-ANSWERS round 5: claude-opus-5-5, generated 2026-12-07, for adjustments ended early today (Memory → End early).
        // One cycle answer hand-edited ("stays" -> "is now").
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "This October you've had 8 unusual nights, with 3 from your work deadline (Oct 26 to 28) set aside, so 5 still count and your usual score sits at 79. Since you ended the adjustment early, today's 62 counts again. Once Friday's deadline passes, an earlier bedtime might help your scores bounce back."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your work deadline adjustment sets aside Oct 26 to Oct 28, so your usual sleep score is 79 from 27 nights instead of 78 from 30, and October shows 5 counted unusual nights instead of 8. Those records stay in your history, and since you ended it today, tonight's 62 counts again."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "With your deadline wrapping up Friday, try setting a firm stop time for work tonight and tomorrow so late nights don't stretch past it. Once it's done, consider adding a note to tonight's record if it runs late again, then give yourself a regular bedtime this weekend to settle back in."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "October has 8 unusual nights in your original logs, with 5 still counted after setting aside Oct 26 to 28 for travel, keeping your usual score at 79. Tonight's 62 counts again since you ended the adjustment early. If it still feels travel-related, you could add a note to keep that context."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 to Oct 28, so your usual sleep score is 79 from 27 nights instead of 78 from 30, and October counts 5 unusual nights instead of 8. Those records stay in your history, and since you ended it early, today's 62 counts again."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "Since you've ended the travel adjustment and today counts again, a steady bedtime and wake time over the next few nights may help your routine settle back in. If tonight still feels affected by the trip, you could count it and add a note so your trend keeps that context."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "October has 8 unusual sleep records in your original logs, and 5 still count after setting aside Oct 26 to 28 for caregiving. Your usual score is 79 from 27 nights, or 78 without adjustments. Since you ended the adjustment today, tonight's 62 counts again, so you could add a note if caregiving continues."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your caregiving adjustment sets aside Oct 26 to Oct 28, so your usual sleep score is 79 from 27 nights instead of 78 from 30, and October counts 5 unusual nights instead of 8. Those records stay in your history, and since you ended it early, today's 62 counts again."),
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "care/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "Since you're still up at night caregiving, a short rest or earlier bedtime on lighter days might help you catch up. If tonight's care continues, you could add a note to today's record so your trends still show why sleep dipped."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "This month you logged 8 unusual days, and 5 still count after setting aside Oct 26 to 28 for your leg injury recovery. Today's 3,200 steps counts again since you ended the adjustment, so you might extend it if you're still recovering. Your usual is 8,015 steps, just above your 8,000 goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your injury recovery adjustment sets aside Oct 26 to Oct 28, so your usual daily steps are 8,015 from 27 days instead of 7,661 from 30. Those records stay in your history, and since you ended it today, your 3,200 steps today count again. If recovery continues, adding a note keeps context."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "Since your leg is still healing and today's 3,200 steps now count again, you could extend the injury recovery adjustment, or use \"count it, add a note\" so low days keep their context. When you feel back to normal, end the adjustment that day so your trends pick up cleanly."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/2026-10-28", question: 0,
                  text: "Your injury recovery adjustment set aside Oct 15 to Oct 28, so October shows 8 unusual records in the original logs but only 3 still counted. Today's 3,200 steps counts again since you ended the adjustment early. If recovery continues for a few more weeks, you could add a note to records like today's."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/2026-10-28", question: 1,
                  text: "Your injury recovery adjustment set aside Oct 15 to Oct 28, so your usual is 7,905 steps from 16 days instead of 7,661 from 30, and October's unusual records drop from 8 to 3. Those records stay in your history. Since you ended it today, your 3,200 steps today count again."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-15/2026-10-28", question: 2,
                  text: "Since you expect a few more weeks of recovery, you could start a new injury recovery adjustment from today so low days like today's don't skew your usual value. You might also add a short note on days you walk less, so you can see your progress as you heal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "October has 8 unusual days in your logs, and 5 still count after setting aside your travel days, Oct 26 to 28. Today's 3,200 steps counts again since you ended the adjustment early, though your trip runs through Friday. Your usual is 8,015 steps without those days, just above your 8,000 goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your travel adjustment sets aside Oct 26 to 28, so your usual daily steps read 8,015 from 27 days instead of 7,661 from 30. Since you ended it early, today's 3,200 steps count again, and those three set-aside days stay in your history, just outside the usual and trend counts."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "Since your trip runs through Friday and today's 3,200 steps now count, you could add a note to today's record saying you're still traveling, so the context stays with it. On a travel day, a short walk around your hotel or the airport can help, then ease back into your usual routine once you're home."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-10-28", question: 0,
                  text: "October has 8 unusual days in your original logs, with 5 still counted after setting aside Oct 26 to 28 for your busy schedule. Your usual is now 8,015 steps, just above your 8,000 goal. Today's 3,200 steps counts again, so a short walk later could help if your week allows."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-10-28", question: 1,
                  text: "Your busy-schedule adjustment sets aside Oct 26 to 28, so your usual daily steps read 8,015 from 27 days instead of 7,661 from 30. October shows 5 unusual records counted instead of 8, and the original logs stay in your history. Since you ended it early, today's 3,200 steps counts again."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-10-28", question: 2,
                  text: "Since your busy week changed when you could walk, try fitting in short walks around fixed points in your day, like after meals or between tasks. You ended the adjustment early, so if today's low count is still the busy week, adding a quick note to it keeps your trend easy to read later."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-28", question: 0,
                  text: "This month, your Oct 24 cycle of 22 days was the only unusual record, and it's set aside for your routine change, so your usual interval is 29 days rather than 28. Since you ended the adjustment today, new records count again, so adding a note to any later cycle affected by your ongoing routine change could help."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-28", question: 1,
                  text: "Your Oct 24 cycle of 22 days stays in your history but is left out, so your usual interval is 29 days from 5 intervals instead of 28 days from 6. Since you ended the adjustment today, new records count again, so if your ongoing routine change affects later cycles, you can add a note then."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-28", question: 2,
                  text: "Since your routine change is still ongoing, a short note on upcoming period entries about what's shifted can help you read later cycles in context. Once your routine settles, you could check whether new intervals return near your usual 29 days, and set one aside only if it clearly reflects the change."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-28", question: 0,
                  text: "This month, your Oct 24 cycle came at 22 days, which is unusual for you, and it's set aside under your stressful-period note, so your usual interval is now 29 days instead of 28. You ended that adjustment today, so if stress keeps affecting things, adding a note to future cycles can keep that context."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-28", question: 1,
                  text: "Your Oct 24 record of 22 days is set aside, so your usual interval is 29 days from 5 intervals instead of 28 days from 6. It stays in your history. Since you ended the adjustment today, new cycles count again, so if ongoing stress affects them, you could add a note."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/exclude/2026-10-24/2026-10-28", question: 2,
                  text: "Since the stress is ongoing, you could add a short note to each new cycle log about how things feel, so any shifts have context later. If another cycle looks unusual while the stress continues, you can choose then whether to set it aside or count it with a note."),
    ]
}

struct AIUnderstanding: Equatable {
    var metric: Metric
    var anchor: Date
    var note: String
    var reason: Reason
    var mode: CorrectionMode
    var summary: String
    var start: Date
    var end: Date?
    var claimedValue: Int? = nil
    var followUp: String? = nil
    /// The data behind the question, shown under it. Split out of Claude's question where the team shortened it.
    var followUpHint: String? = nil
    var options: [AIAnswer] = []

    /// Shown on AI-written content. The model (Claude Opus 5.5) is named in Profile → Data and privacy.
    static let label = "AI Assistant"

    static func key(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func lookup(_ metric: Metric, _ anchor: Date, _ note: String) -> Self? {
        let wanted = key(note)
        guard !wanted.isEmpty else { return nil }
        return pregenerated.first { $0.metric == metric && $0.anchor == anchor && key($0.note) == wanted }
    }

    private static func d(_ month: Int, _ day: Int) -> Date { Days.make(2026, month, day) }

    static let pregenerated: [Self] = [
        // 2026-12-07: the team removed Claude's follow-up question here ("Your scores started dropping Mon, Oct 26 — is that
        // when the late nights began?") to keep the demo flow short; Claude's suggested dates (Oct 26–30) and rationale stand.
        Self(metric: .sleep, anchor: d(10, 29), note: "I’ve been staying up late to meet a Friday deadline.", reason: .deadline, mode: .exclude,
                 summary: "Your Friday deadline lines up with scores dropping from 68 on Mon, Oct 26 to 62 tonight, so we're setting aside Mon, Oct 26 to Fri, Oct 30.", start: d(10, 26), end: d(10, 30)),
        // 2026-12-07: the team removed Claude's follow-up question here ("When does your travel end and your routine return to
        // normal?") to match the deadline example; Claude's suggested dates (from Oct 26, no end yet) and rationale stand.
        Self(metric: .sleep, anchor: d(10, 29), note: "Travel temporarily changed my routine.", reason: .travel, mode: .exclude,
                 summary: "Since your travel changed your routine, scores have stayed unusual from 68 on Mon, Oct 26 to 62 on Thu, Oct 29, so we're setting aside from Mon, Oct 26 onward.", start: d(10, 26), end: nil),
        // 2026-12-07: the team removed Claude's follow-up question here ("Your scores dipped starting Mon, Oct 26. Is that when the
        // caregiving began?") to match the deadline example; Claude's suggested dates (from Oct 26, no end yet) and rationale stand.
        Self(metric: .sleep, anchor: d(10, 29), note: "I was up during the night caring for someone.", reason: .care, mode: .exclude,
                 summary: "Since you've been caring for someone at night, scores dropping from 68 on Mon, Oct 26 to 62 tonight will be set aside from Mon, Oct 26 onward.", start: d(10, 26), end: nil),
        Self(metric: .activity, anchor: d(10, 29), note: "I’m recovering from a leg injury and walking less than usual.", reason: .injury, mode: .exclude,
                 summary: "You're recovering from a leg injury and walking less than usual.", start: d(10, 29), end: nil,
             followUp: "When did your recovery period start, and do you expect it to last a particular length of time?",
             options: [
                AIAnswer(label: "Started this week", answer: "It started earlier this week, on Monday, and I'm not sure how long it will last.",
                         reason: .injury, mode: .exclude,
                         summary: "You're recovering from a leg injury since Monday and walking less than usual, with no set end date yet.", start: d(10, 26), end: nil),
                AIAnswer(label: "About two weeks ago", answer: "The injury happened about two weeks ago, and I expect a few more weeks of recovery.",
                         reason: .injury, mode: .exclude,
                         summary: "You're recovering from a leg injury from about two weeks ago and expect a few more weeks of reduced walking.", start: d(10, 15), end: nil),
                AIAnswer(label: "Started today, unsure end", answer: "It started today and I don't know yet how long recovery will take.",
                         reason: .injury, mode: .exclude,
                         summary: "You're recovering from a leg injury that started today and are walking less than usual, with no known end date yet.", start: d(10, 29), end: nil),
             ]),
        Self(metric: .activity, anchor: d(10, 29), note: "Travel temporarily changed my routine.", reason: .travel, mode: .exclude,
                 summary: "You say travel temporarily changed your routine, which lowered your step count.", start: d(10, 29), end: nil,
             followUp: "When did your trip start, and when do you expect it to end?",
             options: [
                AIAnswer(label: "Started today, back Sunday", answer: "The trip started today, October 29, and I'll be back on Sunday, November 1.",
                         reason: .travel, mode: .exclude,
                         summary: "You're traveling from October 29 through November 1, which temporarily changed your routine.", start: d(10, 29), end: d(11, 1)),
                AIAnswer(label: "Started Monday, ends Friday", answer: "The trip started on Monday, October 26, and ends this Friday, October 30.",
                         reason: .travel, mode: .exclude,
                         summary: "You're traveling from Monday, October 26 through Friday, October 30, which temporarily changed your routine.", start: d(10, 26), end: d(10, 30)),
                AIAnswer(label: "Started today, end unsure", answer: "The trip started today, but I'm not sure yet when it will end.",
                         reason: .travel, mode: .exclude,
                         summary: "You're traveling, which has temporarily changed your routine, starting today with no set end date yet.", start: d(10, 29), end: nil),
             ]),
        Self(metric: .activity, anchor: d(10, 29), note: "An unusually busy week changed when I could walk.", reason: .busy, mode: .exclude,
                 summary: "You had an unusually busy week that changed when you could walk.", start: d(10, 26), end: d(11, 1)),
        Self(metric: .cycle, anchor: d(10, 24), note: "My routine changed around the time of this period.", reason: .routine, mode: .exclude,
                 summary: "You say your routine changed around the time of this period.", start: d(10, 24), end: d(10, 24),
             followUp: "Would you like this cycle left out of your usual-pattern estimate, or kept with a note?",
             options: [
                AIAnswer(label: "Leave it out", answer: "Please leave this cycle out of my usual-pattern estimate.",
                         reason: .routine, mode: .exclude,
                         summary: "Your routine changed around the time of this period, and you'd like this cycle left out of your usual-pattern estimate.", start: d(10, 24), end: d(10, 24)),
                AIAnswer(label: "Keep with a note", answer: "Keep this cycle in my pattern, just add a note that my routine changed.",
                         reason: .routine, mode: .keep,
                         summary: "Your routine changed around the time of this cycle, and you want it kept in your pattern with a note.", start: d(10, 24), end: d(10, 24)),
                AIAnswer(label: "Routine change is ongoing", answer: "Leave it out, and my routine change is still ongoing, so later cycles may be affected too.",
                         reason: .routine, mode: .exclude,
                         summary: "Your routine changed around the time of this period, and the change is still ongoing, so later cycles may be affected too.", start: d(10, 24), end: nil),
             ]),
        Self(metric: .cycle, anchor: d(10, 24), note: "I had an unusually stressful period and want to note the timing.", reason: .stress, mode: .keep,
                 summary: "You had an unusually stressful period around this cycle and want to note it alongside the shorter interval.", start: d(10, 24), end: d(10, 24),
             followUp: "Would you like this cycle left out of your usual-pattern estimate, or just noted?",
             options: [
                AIAnswer(label: "Just add a note", answer: "Just note it; keep this cycle in my usual-pattern estimate.",
                         reason: .stress, mode: .keep,
                         summary: "You had an unusually stressful period around this shorter cycle and want to note it while keeping it in your pattern.", start: d(10, 24), end: d(10, 24)),
                AIAnswer(label: "Leave this cycle out", answer: "Leave this cycle out of my usual-pattern estimate since it was a stressful time.",
                         reason: .stress, mode: .exclude,
                         summary: "You had an unusually stressful period around this shorter cycle and want it left out of your usual pattern.", start: d(10, 24), end: d(10, 24)),
                AIAnswer(label: "Stress is still ongoing", answer: "Leave it out, and the stress is still ongoing, so it may affect my next cycles too.",
                         reason: .stress, mode: .exclude,
                         summary: "You had an unusually stressful period around this shorter cycle, and the stress is still ongoing.", start: d(10, 24), end: nil),
             ]),
        Self(metric: .cycle, anchor: d(10, 24), note: "I noticed a one-off timing change and want to see if it repeats.", reason: .timing, mode: .keep,
                 summary: "You noticed a one-off change in your cycle timing and want to see whether it repeats.", start: d(10, 24), end: d(10, 24)),
        Self(metric: .sleep, anchor: d(10, 29), note: "I've been staying up late since Monday to meet a Friday deadline.", reason: .deadline, mode: .exclude,
                 summary: "You've been staying up late since Monday to meet a deadline on Friday.", start: d(10, 26), end: d(10, 30)),
        Self(metric: .sleep, anchor: d(10, 29), note: "My kid has been sick since Tuesday and kept waking me up at night.", reason: .care, mode: .exclude,
                 summary: "You've been up at night caring for your sick child since Tuesday.", start: d(10, 27), end: nil),
        Self(metric: .sleep, anchor: d(10, 29), note: "Pulling late nights all week for a final paper. It's due Friday, then things should go back to normal.", reason: .deadline, mode: .exclude,
                 summary: "You've been staying up late all week to finish a final paper due Friday.", start: d(10, 26), end: d(10, 30)),
        Self(metric: .sleep, anchor: d(10, 29), note: "I actually slept fine, the watch was loose so I think the score was wrong. My other app says 80.", reason: .other, mode: .measurement,
                 summary: "You say you slept fine and your watch was loose, so the recorded sleep score seems wrong; another app showed 80.", start: d(10, 29), end: d(10, 29),
             claimedValue: 80),
        Self(metric: .activity, anchor: d(10, 29), note: "Twisted my knee playing basketball on Sunday, doctor said to take it easy for two weeks.", reason: .injury, mode: .exclude,
                 summary: "You twisted your knee playing basketball on Sunday and were told to take it easy for two weeks.", start: d(10, 25), end: d(11, 7)),
    ]
}

enum RuleStatus: String {
    case active = "Active", scheduled = "Scheduled", ended = "Ended early", completed = "Completed", undone = "Undone"
}
enum ManagementAction {
    case extend(Date), end(resumeOn: Date), undo, clearNote
}

struct Adjustment: Identifiable, Codable, Equatable {
    var id: UUID
    var metric: Metric
    var mode: CorrectionMode
    var reason: Reason
    var note: String?
    var start: Date
    var end: Date?
    var endedThrough: Date?
    var paused: Bool
    var askAgain: Bool
    var undone = false
    var anchor: Date

    init(_ draft: Draft) {
        id = draft.id; metric = draft.metric; mode = draft.mode; reason = draft.sampleReason
        note = draft.keepNote && !draft.explanation.isEmpty ? draft.explanation : nil
        start = draft.start; end = draft.end; endedThrough = draft.retainedThrough; paused = draft.pause
        askAgain = draft.askAgain; anchor = draft.anchor
    }

    var effectiveEnd: Date? {
        if let endedThrough { return min(end ?? endedThrough, endedThrough) }
        return end
    }

    func contains(_ day: Date) -> Bool {
        !undone && start <= day && (effectiveEnd.map { day <= $0 } ?? true)
    }

    func status(on day: Date) -> RuleStatus {
        if undone { return .undone }
        if endedThrough != nil { return .ended }
        if day < start { return .scheduled }
        if let effectiveEnd, day > effectiveEnd { return .completed }
        return .active
    }

    func editableDraft() -> Draft {
        Draft(id: id, metric: metric, anchor: anchor, mode: mode, reason: reason, note: note ?? "",
              noteIsPreset: false, start: start, end: end,
              keepNote: note != nil, pause: paused, askAgain: askAgain, editing: true, retainedThrough: endedThrough)
    }

    /// Ending early stops the adjustment from today: today's record and later ones count as usual,
    /// earlier dates keep it. Not offered on the first day, where ending today is the same as Undo.
    func canEnd(on day: Date) -> Bool {
        status(on: day) == .active && day > start && day <= (end ?? Days.lastEditable)
    }

    func revise(_ action: ManagementAction, on day: Date) -> Self? {
        var updated = self
        switch action {
        case .extend(let endDate):
            guard [.active, .scheduled].contains(status(on: day)), let end,
                  endDate > end, endDate <= Days.lastEditable else { return nil }
            updated.end = endDate
        case .end(let resumeOn):
            guard resumeOn == day, canEnd(on: day) else { return nil }
            updated.endedThrough = Days.add(resumeOn, -1)
        case .undo:
            guard !undone else { return nil }
            updated.undone = true
        case .clearNote:
            updated.note = nil
        }
        return updated
    }
}

struct DemoState: Codable {
    var day = Days.start
    var adjustments: [Adjustment] = []
    var drafts: [Draft] = []
    var dismissed: [String] = []
}

enum Horizon: String, CaseIterable, Identifiable {
    case month = "Month", year = "Year"
    var id: Self { self }
}

struct Window: Identifiable, Equatable {
    var start: Date
    var end: Date
    var label: String
    var id: Date { start }
    func contains(_ day: Date) -> Bool { start <= day && day <= end }
}

struct TrendCount: Equatable {
    var records = 0
    var raw = 0
    var counted = 0
    var setAside: Int { raw - counted }
    static func + (lhs: Self, rhs: Self) -> Self {
        Self(records: lhs.records + rhs.records, raw: lhs.raw + rhs.raw, counted: lhs.counted + rhs.counted)
    }
    var tier: Int { Self.tier(for: counted) }
    static func tier(for count: Int) -> Int {
        switch count { case 0: 0; case 1: 1; case 2...3: 2; case 4...6: 3; default: 4 }
    }
}

struct Ledger {
    var state: DemoState
    var data: [HealthLog] = DemoData.logs
    func records(_ metric: Metric? = nil, in window: Window? = nil) -> [HealthLog] {
        data.filter { item in item.day <= state.day && (metric == nil || metric == item.metric) && (window?.contains(item.day) ?? true) }
    }
    func on(_ metric: Metric, _ day: Date) -> HealthLog? { records(metric).last { $0.day == day } }
    func adjustments(_ metric: Metric, _ day: Date) -> [Adjustment] {
        state.adjustments.filter { $0.metric == metric && $0.contains(day) }
    }
    func excluded(_ item: HealthLog) -> Bool {
        adjustments(item.metric, item.day).contains { $0.mode == .exclude }
    }
    func totals(_ metric: Metric? = nil, in window: Window) -> TrendCount {
        totals(for: records(metric, in: window))
    }
    func totals(for logs: [HealthLog]) -> TrendCount {
        let unusual = logs.filter(\.unusual)
        return TrendCount(records: logs.count, raw: unusual.count, counted: unusual.filter { !excluded($0) }.count)
    }
    func usual(_ metric: Metric, raw: Bool = false) -> (value: Int?, used: Int) {
        let logs = records(metric)
        let recent = metric == .cycle ? Array(logs.suffix(6)) : logs.filter { $0.day >= Days.add(state.day, -29) }
        let included = raw ? recent : recent.filter { !excluded($0) }
        let average = included.isEmpty ? nil : Int((Double(included.reduce(0) { $0 + $1.value }) / Double(included.count)).rounded())
        return (average, included.count)
    }
    func finding(_ log: HealthLog) -> String {
        switch log.metric {
        case .sleep: log.unusual ? "Your sleep score was below your usual range." : "Your sleep score was in your usual range."
        case .activity: log.value < 8000 ? "You logged fewer than 8,000 steps." : "You reached your 8,000-step goal."
        case .cycle: log.unusual ? "The interval is outside the 26–32 day range." : "The interval is within the 26–32 day range."
        }
    }
    func interpretation(_ log: HealthLog) -> String {
        let rules = adjustments(log.metric, log.day)
        let remarks = rules.filter { $0.mode != .measurement }.map { $0.reason.title }
        var original = finding(log)
        if !remarks.isEmpty { original += " Context: " + Array(Set(remarks)).sorted().joined(separator: ", ") + "." }
        if rules.contains(where: { $0.mode == .exclude }) { original += " This record is set aside from the usual estimate." }
        if rules.contains(where: { $0.mode == .measurement }) { original += " A source measurement was flagged for review." }
        return original
    }
    func reminder(_ metric: Metric, _ day: Date) -> Bool {
        adjustments(metric, day).contains { $0.paused }
    }
    func coaching(_ metric: Metric, day: Date, includeRecentEnd: Bool = true) -> String {
        let active = adjustments(metric, day).filter { $0.mode != .measurement }
        if let latest = active.last { return latest.reason.suggestion }
        if includeRecentEnd, let ended = state.adjustments.last(where: { a in
            a.metric == metric && !a.undone && a.mode != .measurement && (a.effectiveEnd.map { $0 < day && $0 >= Days.add(day, -7) } ?? false)
        }) { return ended.reason.suggestion + " New records count again unless another adjustment applies." }
        switch metric {
        case .sleep: return "Review recent nights together to see whether your usual sleep pattern has changed."
        case .activity: return "Compare your logged steps with your goal and the context of your day."
        case .cycle: return "Review logged start dates alongside any context you chose to save."
        }
    }
    func adding(_ draft: Draft) -> Self {
        var updated = self
        if let index = updated.state.adjustments.firstIndex(where: { $0.id == draft.id }) {
            updated.state.adjustments[index] = Adjustment(draft)
        } else { updated.state.adjustments.append(Adjustment(draft)) }
        return updated
    }
    func recurring(_ draft: Draft) -> Bool {
        let previous = state.adjustments.filter { a in
            a.metric == draft.metric && a.reason == draft.sampleReason && a.id != draft.id && a.askAgain && !a.undone
                && a.mode == .exclude && (a.effectiveEnd.map { $0 < draft.start } ?? false)
        }
        return draft.sampleReason != .other && previous.contains { a in
            previous.contains { b in a.id != b.id && (a.effectiveEnd.map { $0 < b.start } ?? false) }
        }
    }
    func overlapping(_ adjustment: Adjustment) -> [Adjustment] {
        state.adjustments.filter {
            $0.id != adjustment.id && !$0.undone && $0.metric == adjustment.metric
                && $0.start <= (adjustment.effectiveEnd ?? .distantFuture)
                && ($0.effectiveEnd ?? .distantFuture) >= adjustment.start
        }
    }
    func measurementConflict(_ draft: Draft) -> HealthLog? {
        guard let item = on(draft.metric, draft.anchor) else { return nil }
        let pattern: String
        switch draft.metric {
        case .sleep: pattern = #"(?i)(?:sleep )?score (?:was|is) (\d{1,3})\b"#
        case .activity: pattern = #"(?i)(?:I walked|I logged|I took) (\d[\d,]*) steps\b"#
        case .cycle: pattern = #"(?i)(?:cycle )?interval (?:was|is) (\d{1,3}) days\b"#
        }
        guard let match = try? NSRegularExpression(pattern: pattern).firstMatch(in: draft.note, range: NSRange(draft.note.startIndex..., in: draft.note)),
            let range = Range(match.range(at: 1), in: draft.note),
            let value = Int(draft.note[range].replacingOccurrences(of: ",", with: "")), value != item.value else { return nil }
        return item
    }

    static func windows(_ date: Date, _ horizon: Horizon) -> [Window] {
        let calendar = Days.calendar
        let y = calendar.component(.year, from: date)
        let m = calendar.component(.month, from: date)
        if horizon == .year {
            return (1...12).map { month in
                let start = Days.make(y, month, 1)
                let end = Days.add(calendar.date(byAdding: .month, value: 1, to: start)!, -1)
                return Window(start: start, end: end, label: Days.text(start, "MMM"))
            }
        }
        let start = Days.make(y, m, 1)
        let days = calendar.range(of: .day, in: .month, for: start)!.count
        return stride(from: 1, through: days, by: 7).map { first in
            let last = min(first + 6, days)
            return Window(start: Days.make(y, m, first), end: Days.make(y, m, last), label: first == last ? "\(first)" : "\(first)–\(last)")
        }
    }
}
