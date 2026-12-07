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
        case .deadline: "I’ve been staying up late since Monday to meet a Friday deadline."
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
        reason ?? metric.options.first { r in r.keywords.contains { note.localizedCaseInsensitiveContains($0) } } ?? .other
    }

    var hasContext: Bool { reason != nil || !explanation.isEmpty }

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
    var claudeSummary: String? { chosenAnswer?.summary ?? understanding?.summary }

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
}

/// Real Claude Opus 5.5 output (effort low, structured JSON), generated once on 2026-12-02 and stored here so the
/// demo runs offline. The app looks up an exact explanation for a given record; anything else uses the keyword fallback.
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
        AskAnswer(metric: .sleep, day: Days.make(2026, 10, 29), signature: "deadline/exclude/2026-10-26/2026-10-30", question: 2,
                  text: "Your work deadline adjustment runs through Oct 30, so tonight's record will also be set aside, and your usual score stays at 80. Since your scores have dipped each night this week, a simple wind-down routine, like stepping away from work an hour before bed, might be worth trying as the deadline wraps up."),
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
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "injury/exclude/2026-10-29/open", question: 2,
                  text: "Since you're recovering from an injury, today's 3,200 steps is set aside and stays out of your usual 7,814-step count. You could keep adding the injury context as low days come, and when you feel ready, check whether Oct 26 to 28 also belong in that recovery period."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 0,
                  text: "October has 8 unusual days in your original logs, with four in a row from Oct 26 to Oct 29, each lower than the last. Today's 3,200 steps is set aside for travel, so your usual is now 7,814 steps from 29 days, just under your 8,000 goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 1,
                  text: "Your travel adjustment sets aside today's 3,200 steps, so your usual daily steps read 7,814 from 29 days instead of 7,661 from 30. October now counts 7 unusual records instead of 8, and 2026 counts 42 instead of 43. Today's original record stays in your history."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "travel/exclude/2026-10-29/open", question: 2,
                  text: "You've been under 6,000 steps since Oct 26, and today's 3,200 is set aside as travel, so your usual is 7,814 steps. While you're away, you could try a short walk near where you're staying or take stairs when you can. Once you're home, aim to ease back toward your 8,000-step goal."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 0,
                  text: "This month had 8 unusual days, and 4 of them, Oct 26 to 29, are set aside under your busy schedule adjustment, so 4 still count. Without them your usual is 8,201 steps, above your 8,000 goal. Those set-aside days stay in your history, just outside the trend."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 1,
                  text: "Your Busy schedule adjustment sets aside Oct 26 to 29, so your usual daily steps read 8,201 from 26 days instead of 7,661 from 30. October now counts 4 unusual records instead of 8, though all original records stay in your history."),
        AskAnswer(metric: .activity, day: Days.make(2026, 10, 29), signature: "busy/exclude/2026-10-26/2026-11-01", question: 2,
                  text: "Your busy-schedule adjustment runs through November 1, so these low days stay in your history but don't drag down your usual 8,201 steps. While things are hectic, you could try short walks between commitments, then aim to get back toward your 8,000-step goal once the week eases."),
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
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "routine/exclude/2026-10-24/2026-10-24", question: 2,
                  text: "Since you set aside your 22-day interval on Oct 24 as a routine change, you could add a short note about what changed so the context stays clear later. Your usual interval is still 29 days, so watching whether your next cycle lands near that can show if things have settled."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 0,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your usual 28 and outside the 26–32 day range, so it's flagged as unusual. You added a note about a stressful period and chose to keep it counted, so it still shapes your trends with that context attached."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 1,
                  text: "Your Oct 24 cycle of 22 days now carries a \"Stressful period\" note, but it's still counted, so October keeps 1 unusual record and 2026 keeps 2. Your usual interval stays at 28 days from 6 intervals, and the original log is unchanged."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "stress/keep/2026-10-24/2026-10-24", question: 2,
                  text: "Your Oct 24 cycle of 22 days stays counted, with a note that it fell during a stressful period, so your usual interval remains 28 days. You could keep logging your next start date and see whether it returns to your recent 29-day pattern, adding a note if stress continues."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 0,
                  text: "Your Oct 24 cycle came after 22 days, shorter than your steady run of 29-day intervals since June. You marked it as a one-off change and chose to count it with a note, so it still shows as unusual this month, and your usual interval stays at 28 days."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 1,
                  text: "Your one adjustment marks the 22-day interval on Oct 24 as a one-off cycle change, but you chose to count it with a note, so it still counts. Your usual interval stays at 28 days from 6 intervals, and October still shows 1 unusual record, with 2 so far in 2026. Your original logs are unchanged."),
        AskAnswer(metric: .cycle, day: Days.make(2026, 10, 29), signature: "timing/keep/2026-10-24/2026-10-24", question: 2,
                  text: "Your Oct 24 cycle of 22 days is still counted, with a note marking it as a one-off change, so your usual interval stays 28 days. You could keep logging as normal and see whether your next interval returns to around 29 days like your earlier ones."),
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
    var options: [AIAnswer] = []

    static let label = "Claude Opus 5.5"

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
        Self(metric: .sleep, anchor: d(10, 29), note: "I’ve been staying up late to meet a Friday deadline.", reason: .deadline, mode: .exclude,
                 summary: "You've been staying up late to meet a deadline this Friday.", start: d(10, 29), end: d(10, 30),
             followUp: "When did the late nights for this deadline start?",
             options: [
                AIAnswer(label: "Just last night", answer: "It started last night, Wednesday the 28th, so this is the first late night.",
                         reason: .deadline, mode: .exclude,
                         summary: "You've been staying up late to meet a Friday deadline, starting with Wednesday night, which is this record.", start: d(10, 29), end: d(10, 30)),
                AIAnswer(label: "Earlier this week", answer: "The late nights started on Monday, October 26.",
                         reason: .deadline, mode: .exclude,
                         summary: "You've been staying up late since Monday, October 26 to meet a Friday deadline.", start: d(10, 26), end: d(10, 30)),
                AIAnswer(label: "About a week ago", answer: "I've been staying up late for about a week, since around Thursday, October 22.",
                         reason: .deadline, mode: .exclude,
                         summary: "You've been staying up late for about a week to meet a Friday deadline.", start: d(10, 22), end: d(10, 30)),
             ]),
        Self(metric: .sleep, anchor: d(10, 29), note: "Travel temporarily changed my routine.", reason: .travel, mode: .exclude,
                 summary: "You're traveling, which temporarily changed your sleep routine.", start: d(10, 29), end: nil,
             followUp: "When did your trip start, and when do you expect your routine to return to normal?",
             options: [
                AIAnswer(label: "Started this week", answer: "The trip started this week, on Monday, and I'll be back to normal after this weekend.",
                         reason: .travel, mode: .exclude,
                         summary: "You've been traveling since Monday, which temporarily changed your sleep routine until after this weekend.", start: d(10, 26), end: d(11, 1)),
                AIAnswer(label: "Just today, back tomorrow", answer: "The travel was just today; my routine should be back to normal tomorrow.",
                         reason: .travel, mode: .exclude,
                         summary: "You traveled today, which temporarily shifted your sleep routine, and you expect it to be back to normal tomorrow.", start: d(10, 29), end: d(10, 29)),
                AIAnswer(label: "Started today, end unsure", answer: "The trip started today and I'm not sure yet when my routine will be back to normal.",
                         reason: .travel, mode: .exclude,
                         summary: "You started a trip today that has temporarily changed your sleep routine, and you're not sure yet when it will return to normal.", start: d(10, 29), end: nil),
             ]),
        Self(metric: .sleep, anchor: d(10, 29), note: "I was up during the night caring for someone.", reason: .care, mode: .exclude,
                 summary: "You were up during the night caring for someone, which shortened your sleep.", start: d(10, 29), end: nil,
             followUp: "Was this just one night, or is it likely to continue for a while?",
             options: [
                AIAnswer(label: "Just this one night", answer: "It was just this one night.",
                         reason: .care, mode: .exclude,
                         summary: "You were up during the night caring for someone, and it was just this one night.", start: d(10, 29), end: d(10, 29)),
                AIAnswer(label: "A few more nights", answer: "It'll probably continue for a few more nights, through the end of this week.",
                         reason: .care, mode: .exclude,
                         summary: "You were up during the night caring for someone, and this will likely continue through the end of this week.", start: d(10, 29), end: d(11, 1)),
                AIAnswer(label: "Ongoing, no end yet", answer: "It's likely to continue for a while and I don't know when it will end.",
                         reason: .care, mode: .exclude,
                         summary: "You were up during the night caring for someone, and this is likely to continue for a while with no known end date.", start: d(10, 29), end: nil),
             ]),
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

    func revise(_ action: ManagementAction, on day: Date) -> Self? {
        var updated = self
        switch action {
        case .extend(let endDate):
            guard [.active, .scheduled].contains(status(on: day)), let end,
                  endDate > end, endDate <= Days.lastEditable else { return nil }
            updated.end = endDate
        case .end(let resumeOn):
            guard status(on: day) == .active, resumeOn > start, resumeOn >= day, resumeOn <= Days.add(day, 1),
                  end.map({ $0 > day && resumeOn <= $0 }) ?? true else { return nil }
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
