import Foundation

@main struct LedgerTests {
    static func main() throws {
        func date(_ day: Int) -> Date { Days.make(2026, 10, day) }
        let today = Days.start
        let before = Ledger(state: DemoState())
        let month = Ledger.windows(today, .year)[9]
        let year = Window(start: Days.first, end: Days.make(2026, 12, 31), label: "2026")
        let finalTile = Ledger.windows(today, .month).last!
        let log = before.on(.sleep, today)!
        let work = Draft(metric: .sleep, anchor: today, reason: .deadline, note: Reason.deadline.example,
                         start: date(26), end: date(30), pause: true)
        let after = before.adding(work)
        let oldMonth = before.totals(.sleep, in: month)
        let newMonth = after.totals(.sleep, in: month)
        precondition(log.value == 62 && log.note!.contains("5 hr 02 min") && after.on(.sleep, today) == log)
        precondition(oldMonth.counted - newMonth.counted == 4 && oldMonth.raw == newMonth.raw && oldMonth.records == newMonth.records)
        precondition(oldMonth.tier == 4 && newMonth.tier == 3, "October’s tile in Year must visibly change")
        precondition(before.totals(.sleep, in: finalTile).tier == 1 && after.totals(.sleep, in: finalTile).tier == 0)
        precondition(before.totals(.sleep, in: year).counted - after.totals(.sleep, in: year).counted == 4)
        precondition(after.usual(.sleep).used == before.usual(.sleep).used - 4)
        precondition(after.reminder(.sleep, today) && after.coaching(.sleep, day: today).contains("deadline"))
        print("✓ Original 62 stays intact. October counted unusual: \(oldMonth.counted) → \(newMonth.counted). Last tile: 1 → 0.")

        let todayWindow = Window(start: today, end: today, label: "")
        let todayFlags = before.totals(in: todayWindow)
        let adjustedToday = after.totals(in: todayWindow)
        precondition(todayFlags.records == 2 && todayFlags.raw == 2 && todayFlags.counted == 2)
        precondition(adjustedToday.records == 2 && adjustedToday.raw == 2 && adjustedToday.counted == 1)
        precondition(adjustedToday.setAside == 1 && !after.excluded(after.on(.activity, today)!))
        let tomorrowWindow = Window(start: date(30), end: date(30), label: "")
        precondition(after.totals(in: tomorrowWindow).records == 0)
        precondition(Metric.allCases.reduce(TrendCount()) { $0 + before.totals($1, in: month) } == before.totals(in: month))
        print("✓ Daily flags combine logged metrics, visibly drop 2 → 1 after the sleep adjustment, and skip future logs.")

        var later = after
        later.state.day = date(31)
        precondition(later.excluded(later.on(.sleep, date(30))!) && !later.excluded(later.on(.sleep, date(31))!))
        precondition(later.coaching(.sleep, day: date(31)).contains("New records count again"))
        precondition(Adjustment(work).status(on: date(31)) == .completed)
        print("✓ Inclusive end date covers newly revealed logs and resumes normal counting after it.")

        let deadline = Adjustment(work)
        precondition(deadline.canEnd(on: today) && deadline.canEnd(on: date(30)), "End early works through the last day")
        precondition(!deadline.canEnd(on: date(26)) && !deadline.canEnd(on: date(31)), "Not on the first day (that is Undo) or after the end")
        precondition(deadline.revise(.end(resumeOn: date(30)), on: today) == nil, "End early always means from today")
        var lastDay = after
        lastDay.state.day = date(30)
        lastDay.state.adjustments[0] = deadline.revise(.end(resumeOn: date(30)), on: date(30))!
        precondition(!lastDay.excluded(lastDay.on(.sleep, date(30))!) && lastDay.excluded(lastDay.on(.sleep, date(29))!))
        var own = Draft(metric: .sleep, anchor: today, start: today)
        own.toggleReason(.deadline)
        own.toggleReason(.other)
        precondition(own.reason == .other && own.note.isEmpty && !own.hasContext, "Something else clears the example and waits for the person's words")
        own.editExplanation("I was on a red-eye flight home.")
        precondition(own.hasContext && own.sampleReason == .travel, "The reason then follows what they wrote")
        own.editExplanation("Family stuff kept me up.")
        precondition(own.sampleReason == .other)
        print("✓ End early stops the adjustment from today, through its last day; “Something else” waits for the person’s words.")

        let travel = Draft(metric: .sleep, anchor: today, reason: .travel, start: date(28), end: date(30))
        let extended = Adjustment(work).revise(.extend(date(31)), on: today)!
        precondition(extended.contains(date(31)))
        precondition(extended.revise(.extend(date(28)), on: today) == nil)
        let ended = extended.revise(.end(resumeOn: today), on: today)!
        var overlap = after.adding(travel)
        overlap.state.adjustments[0] = ended
        precondition(ended.effectiveEnd == date(28) && ended.status(on: today) == .ended)
        precondition(overlap.adjustments(.sleep, date(27)).map(\.id) == [work.id])
        precondition(overlap.adjustments(.sleep, today).map(\.id) == [travel.id])
        precondition(!overlap.reminder(.sleep, today))
        overlap.state.adjustments[0] = ended.revise(.undo, on: today)!
        precondition(!overlap.excluded(overlap.on(.sleep, date(27))!) && overlap.excluded(log))
        print("✓ Extend, end early and undo respect boundaries and leave separate overlapping reasons intact.")

        var repeating = before
        for (a, b) in [(3, 5), (10, 12)] {
            repeating = repeating.adding(Draft(metric: .sleep, anchor: date(a), reason: .deadline, start: date(a), end: date(b)))
        }
        precondition(repeating.recurring(work))
        repeating.state.adjustments[1].askAgain = false
        precondition(!repeating.recurring(work))
        var keep = work
        keep.mode = .keep
        precondition(before.adding(keep).totals(.sleep, in: month) == oldMonth)
        precondition(before.adding(keep).interpretation(log).contains("Work deadline"))
        print("✓ Recurring matches require two distinct opted-in periods. Counting with a note keeps the trend count.")

        let active = Draft(metric: .activity, anchor: today, reason: .injury, note: Reason.injury.example,
                          start: today, end: nil, keepNote: true, pause: true)
        let cycleLog = before.records(.cycle).last!
        let cycle = Draft(metric: .cycle, anchor: cycleLog.day, reason: .routine, start: cycleLog.day, end: cycleLog.day)
        let combined = before.adding(active).adding(cycle)
        precondition(combined.on(.activity, today)?.value == 3_200 && combined.excluded(combined.on(.activity, today)!))
        precondition(combined.reminder(.activity, today) && combined.coaching(.activity, day: today).contains("recovery"))
        precondition(combined.records(.cycle) == before.records(.cycle) && combined.on(.cycle, cycleLog.day)?.value == 22)
        precondition(combined.totals(.cycle, in: month).counted + 1 == before.totals(.cycle, in: month).counted)
        precondition(combined.totals(.sleep, in: month) == oldMonth)
        print("✓ Activity and cycle corrections alter their own trends and preserve logged steps and period starts.")

        var flagged = active
        flagged.mode = .measurement
        flagged.note = "I walked 5,000 steps."
        flagged.keepNote = false
        let cue = before.measurementConflict(flagged)
        let flaggedState = before.adding(flagged)
        precondition(cue?.value == 3200 && flaggedState.state.adjustments[0].note == nil)
        precondition(flaggedState.totals(.activity, in: month) == before.totals(.activity, in: month))
        precondition(flaggedState.interpretation(cue!).contains("flagged"))
        precondition(Adjustment(active).revise(.clearNote, on: today)?.note == nil)
        let wire = try JSONEncoder().encode(DemoState(day: today, adjustments: combined.state.adjustments, drafts: [work]))
        let stored = try JSONDecoder().decode(DemoState.self, from: wire)
        precondition(stored.drafts == [work] && stored.adjustments == combined.state.adjustments)
        print("✓ Measurement flags do not alter the source. Drafts and saved wording choices survive a storage round-trip.")

        let yearWindows = Ledger.windows(today, .year)
        let november = before.totals(.sleep, in: yearWindows[10])
        precondition(november.records == 0 && november.counted == 0)
        precondition(before.totals(.cycle, in: Ledger.windows(today, .month)[0]).records == 1)
        precondition(yearWindows.reduce(TrendCount()) { $0 + before.totals(.sleep, in: $1) } == before.totals(.sleep, in: year))
        print("✓ The yearly totals match the sum of all 12 months. Future and no-log ranges stay distinct.")

        for zone in ["America/Chicago", "America/Los_Angeles", "Asia/Tokyo", "Pacific/Auckland"] {
            var local = Calendar(identifier: .gregorian)
            local.timeZone = TimeZone(identifier: zone)!
            let selection = Days.toPicker(date(30), using: local)
            precondition(local.component(.day, from: selection) == 30)
            precondition(Days.fromPicker(selection, using: local) == date(30))
        }
        print("✓ Date pickers preserve the same calendar day across negative and positive time zones.")

        var context = Draft(metric: .cycle, anchor: date(24), start: date(24), end: date(24))
        precondition(!context.hasContext)
        context.toggleReason(.routine)
        precondition(context.reason == .routine && context.note == Reason.routine.example && context.understanding != nil)
        context.keepNote = true
        context.toggleReason(.routine)
        precondition(context.reason == nil && !context.hasContext && context.understanding == nil && !context.keepNote)
        context.toggleReason(.routine)
        context.toggleReason(.stress)
        precondition(context.reason == .stress && context.note == Reason.stress.example)
        context.editExplanation("My work hours changed.")
        context.toggleReason(.stress)
        precondition(context.reason == nil && context.hasContext && context.note == "My work hours changed.")
        context.toggleReason(.timing)
        precondition(context.reason == .timing && context.note == "My work hours changed.")
        var existing = Draft(metric: .cycle, anchor: date(24), reason: .routine, note: Reason.routine.example,
                             start: date(24), end: date(24))
        existing.toggleReason(.routine)
        precondition(!existing.hasContext, "Old drafts still clear their prefilled example")
        context.editExplanation(Reason.routine.example)
        context.toggleReason(.routine)
        context = try JSONDecoder().decode(Draft.self, from: JSONEncoder().encode(context))
        context.toggleReason(.routine)
        precondition(context.reason == nil && context.note == Reason.routine.example,
                     "Manually entered wording survives even when it exactly matches a preset")
        print("✓ Context reasons toggle off. Prefilled examples clear or switch, and personal wording survives.")

        for metric in Metric.allCases {
            let anchor = metric == .cycle ? date(24) : today
            for reason in metric.options {
                precondition(AIUnderstanding.lookup(metric, anchor, reason.example) != nil, "No Claude result for the \(metric) example chip \(reason)")
            }
        }
        for ai in AIUnderstanding.pregenerated {
            precondition(before.on(ai.metric, ai.anchor) != nil, "Claude result points at a record that does not exist")
            var filled = Draft(metric: ai.metric, anchor: ai.anchor, note: ai.note, start: ai.anchor, end: ai.anchor)
            precondition(filled.applyUnderstanding() && filled.possibleError == nil, "Claude's dates must include the record")
            precondition(!filled.applyUnderstanding(), "A suggestion applies once per explanation")
        }
        var suggested = Draft(metric: .sleep, anchor: today, note: Reason.deadline.example, start: today, end: today)
        suggested.applyUnderstanding()
        precondition(suggested.reason == .deadline && suggested.mode == .exclude && suggested.start == date(26) && suggested.end == date(30))
        precondition(before.adding(suggested).totals(.sleep, in: month) == newMonth, "The demo’s 8 → 4 holds with Claude’s dates")
        var adjusted = suggested
        adjusted.end = date(31)
        precondition(!adjusted.applyUnderstanding() && adjusted.end == date(31), "Going back must not overwrite the person’s edits")
        var typed = suggested
        typed.note = "Something typed live that was never sent to Claude."
        precondition(typed.understanding == nil && !typed.applyUnderstanding())
        precondition(AIUnderstanding.lookup(.sleep, date(30), Reason.deadline.example) == nil, "A result only applies to the record it was generated for")
        var editingSaved = suggested
        editingSaved.editing = true
        editingSaved.aiNote = nil
        precondition(!editingSaved.applyUnderstanding(), "Editing a saved adjustment keeps its own values")
        var moved = Draft(metric: .sleep, anchor: date(29), note: Reason.deadline.example, start: date(29), end: date(29))
        precondition(moved.applyUnderstanding() && moved.followsSuggestion, "Claude's rationale applies to its own dates")
        moved.end = date(31)
        precondition(!moved.followsSuggestion && moved.reason == .deadline, "Edited dates hide the rationale; the context stays")
        print("✓ Every example chip has a pre-generated Claude result; suggestions pre-fill once, include the record, and keep the demo’s 8 → 4.")

        for ai in AIUnderstanding.pregenerated {
            precondition((ai.followUp == nil) == ai.options.isEmpty, "A follow-up question comes with Claude's replies, and only then")
            for reply in ai.options {
                var answered = Draft(metric: ai.metric, anchor: ai.anchor, note: ai.note, start: ai.anchor, end: ai.anchor)
                answered.applyUnderstanding()
                precondition(answered.openQuestion == ai.followUp)
                answered.choose(reply)
                precondition(answered.chosenAnswer == reply && answered.openQuestion == nil && answered.claudeSummary == (reply.pickStart ? ai.summary : reply.summary))
                precondition(answered.reason == reply.reason && answered.mode == reply.mode && answered.start == reply.start && answered.end == reply.end)
                precondition(answered.possibleError == nil, "Claude's updated dates must still include the record")
                answered.reopenQuestion()
                precondition(answered.openQuestion == ai.followUp && answered.start == reply.start, "Reopening keeps values until a new reply")
            }
        }
        let routine = AIUnderstanding.lookup(.cycle, date(24), Reason.routine.example)!
        var leaveOut = Draft(metric: .cycle, anchor: date(24), note: routine.note, start: date(24), end: date(24))
        leaveOut.applyUnderstanding()
        leaveOut.choose(routine.options.first { $0.label == "Leave it out" }!)
        var novemberCycle = before.adding(leaveOut)
        novemberCycle.state.day = Days.make(2026, 11, 15)
        precondition(novemberCycle.excluded(novemberCycle.on(.cycle, date(24))!), "The chosen cycle is set aside")
        precondition(!novemberCycle.excluded(novemberCycle.on(.cycle, Days.make(2026, 11, 13))!), "“This cycle only” leaves the next cycle counted")
        var skipped = leaveOut
        skipped.reopenQuestion(); skipped.skipQuestion()
        precondition(skipped.openQuestion == nil && skipped.chosenAnswer == nil && skipped.start == date(24))
        var reworded = skipped
        reworded.note = Reason.stress.example
        precondition(reworded.chosenAnswer == nil && reworded.openQuestion == nil, "A reply never carries over to new wording before it is read")
        reworded.applyUnderstanding()
        precondition(reworded.reason == .stress && reworded.aiSkipped == nil && reworded.openQuestion != nil)
        let legacy = #"{"id":"6B1C2A4E-0000-4000-8000-000000000001","metric":"sleep","anchor":0,"mode":"exclude","note":"","start":0,"keepNote":false,"pause":false,"askAgain":true,"dismissedRecurring":false,"editing":false}"#
        precondition((try? JSONDecoder().decode(Draft.self, from: Data(legacy.utf8))) != nil, "Drafts saved by the earlier build still load")
        print("✓ Each of Claude's replies updates the reading and dates, keeps the record in range, and leaves the next cycle counted.")

        // Ask Attune: every metric has Claude answers with no adjustments, after each example chip's suggestion, after each of Claude's replies, and after ending any of them early.
        for metric in Metric.allCases {
            var states = [before]
            let anchor = before.records(metric).last { $0.unusual }!.day
            for reason in metric.options {
                var chip = Draft(metric: metric, anchor: anchor, start: anchor)
                chip.note = reason.example
                precondition(chip.applyUnderstanding())
                states.append(before.adding(chip))
                for reply in chip.understanding!.options where !reply.pickStart {
                    var answered = chip
                    answered.choose(reply)
                    states.append(before.adding(answered))
                }
                // The same states after "End early" today, where the adjustment allows it.
                for state in states.dropFirst() {
                    var ended = state
                    if let index = ended.state.adjustments.indices.first,
                       let revised = ended.state.adjustments[index].revise(.end(resumeOn: before.state.day), on: before.state.day) {
                        ended.state.adjustments[index] = revised
                        states.append(ended)
                    }
                }
            }
            for state in states {
                for question in AskAnswer.questions.indices {
                    precondition(AskAnswer.lookup(state, metric, question) != nil, "Ask answer for \(metric) \(AskAnswer.signature(state, metric)) Q\(question)")
                }
            }
        }
        precondition(AskAnswer.lookup(before.adding(work), .sleep, 1)!.text.contains("26 nights"), "The demo adjustment gets its own answer")
        var nextDay = before
        nextDay.state.day = date(30)
        precondition(AskAnswer.lookup(nextDay, .sleep, 0) == nil, "Another day falls back to rule-based text")
        precondition(AskAnswer.lookup(before.adding(travel), .sleep, 0) == nil, "Hand-picked dates fall back to rule-based text")
        precondition(AskAnswer.pregenerated.allSatisfy { !$0.text.contains("·") })
        precondition(AskAnswer.match("Why was my sleep so low this week?") == (.sleep, 0))
        precondition(AskAnswer.match("How did the deadline change my average?") == (nil, 1))
        precondition(AskAnswer.match("What should I do about my steps?") == (.activity, 2))
        precondition(AskAnswer.match("Is my period late?") == (.cycle, nil))
        print("✓ Ask Attune has Claude answers for every metric before and after each example suggestion, reply and early end, and falls back otherwise.")
    }
}
