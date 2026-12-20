import XCTest
@testable import KestrelCore

/// All tests run in UTC on Wednesday, Dec 2 2026 at 13:52.
final class KestrelCoreTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()

    func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    var now: Date { date(12, 2, 13, 52) }
    var parser: QuickAddParser { QuickAddParser(calendar: calendar) }
    var engine: SuggestionEngine { SuggestionEngine(calendar: calendar) }

    // MARK: Parser

    func testBudgetExampleFromPlan() {
        let p = parser.parse("Draft Q1 budget ~45m #work every 1st", now: now)
        XCTAssertEqual(p.title, "Draft Q1 budget")
        XCTAssertEqual(p.estimateMinutes, 45)
        XCTAssertEqual(p.tags, ["work"])
        XCTAssertEqual(p.recurrence, .monthly(day: 1))
        XCTAssertEqual(p.day, date(1, 1, year: 2027))
        XCTAssertNil(p.time)
    }

    func testPlainTextHasNoSchedule() {
        let p = parser.parse("Call dentist about cleaning", now: now)
        XCTAssertEqual(p.title, "Call dentist about cleaning")
        XCTAssertFalse(p.hasExplicitSchedule)
    }

    func testNextWeekdayWithTime() {
        let p = parser.parse("Pay rent next tue 3pm", now: now)
        XCTAssertEqual(p.title, "Pay rent")
        XCTAssertEqual(p.day, date(12, 8))
        XCTAssertEqual(p.time, HourMinute(15))
        XCTAssertEqual(p.scheduledStart(now: now, calendar: calendar)?.start, date(12, 8, 15))
    }

    func testTomorrowAtHalfPast() {
        let p = parser.parse("Lunch with Sam tomorrow at 12:30pm", now: now)
        XCTAssertEqual(p.title, "Lunch with Sam")
        XCTAssertEqual(p.day, date(12, 3))
        XCTAssertEqual(p.time, HourMinute(12, 30))
    }

    func testSplitMeridiem() {
        XCTAssertEqual(parser.parse("Gym 6 pm", now: now).time, HourMinute(18))
    }

    func testDeadlineIsSeparateFromDoOn() {
        let p = parser.parse("Submit report due fri", now: now)
        XCTAssertEqual(p.title, "Submit report")
        XCTAssertEqual(p.deadline, date(12, 4))
        XCTAssertNil(p.day)
    }

    func testSomeday() {
        let p = parser.parse("Learn piano someday", now: now)
        XCTAssertTrue(p.isSomeday)
        XCTAssertEqual(p.title, "Learn piano")
    }

    func testAtWithoutTimeStaysInTitle() {
        XCTAssertEqual(parser.parse("Meet at cafe", now: now).title, "Meet at cafe")
    }

    func testBareNumberIsNotATime() {
        let p = parser.parse("Buy 3 lemons", now: now)
        XCTAssertEqual(p.title, "Buy 3 lemons")
        XCTAssertNil(p.time)
    }

    func testTimeOnlyThatHasPassedMeansTomorrow() {
        let p = parser.parse("Stretch 9am", now: now)
        XCTAssertEqual(p.scheduledStart(now: now, calendar: calendar)?.start, date(12, 3, 9))
    }

    func testRecurringWeekdayWhoseTimeHasPassed() {
        let p = parser.parse("Standup every weekday 9:15am", now: now)
        XCTAssertEqual(p.title, "Standup")
        XCTAssertEqual(p.recurrence, .weekdays)
        XCTAssertEqual(p.day, date(12, 3))
        XCTAssertEqual(p.time, HourMinute(9, 15))
    }

    func testTonight() {
        let p = parser.parse("Pick up groceries tonight", now: now)
        XCTAssertEqual(p.day, date(12, 2))
        XCTAssertEqual(p.time, HourMinute(19))
    }

    func testMonthDayRollsIntoNextYear() {
        XCTAssertEqual(parser.parse("Renew passport nov 3", now: now).day, date(11, 3, year: 2027))
        XCTAssertEqual(parser.parse("Party 12/24", now: now).day, date(12, 24))
    }

    func testInNDays() {
        XCTAssertEqual(parser.parse("Follow up in 3 days", now: now).day, date(12, 5))
    }

    func testDurations() {
        XCTAssertEqual(QuickAddParser.parseDuration("45m"), 45)
        XCTAssertEqual(QuickAddParser.parseDuration("1h30m"), 90)
        XCTAssertEqual(QuickAddParser.parseDuration("1h30"), 90)
        XCTAssertEqual(QuickAddParser.parseDuration("1.5h"), 90)
        XCTAssertEqual(QuickAddParser.parseDuration("2hrs"), 120)
        XCTAssertEqual(QuickAddParser.parseDuration("90"), 90)
        XCTAssertNil(QuickAddParser.parseDuration("abc"))
        XCTAssertNil(QuickAddParser.parseDuration("0m"))
    }

    // MARK: Recurrence

    func testMonthlyClampsToShortMonths() {
        XCTAssertEqual(
            Recurrence.monthly(day: 31).nextOccurrence(after: date(1, 31, year: 2027), calendar: calendar),
            date(2, 28, year: 2027))
    }

    func testWeeklyNext() {
        // Wed Dec 2 → next Monday Dec 7.
        XCTAssertEqual(Recurrence.weekly(weekday: 2).nextOccurrence(after: now, calendar: calendar), date(12, 7))
    }

    // MARK: Suggestions

    func todaysMeetings() -> [DateInterval] {
        [DateInterval(start: date(12, 2, 12), end: date(12, 2, 13, 45)),
         DateInterval(start: date(12, 2, 15), end: date(12, 2, 16))]
    }

    func testThreeChipsMatchThePlan() {
        let chips = engine.suggestions(
            title: "Call dentist about cleaning", tags: [], estimateMinutes: nil, now: now,
            events: todaysMeetings(),
            plannedMinutesByDay: [date(12, 3): 120, date(12, 7): 60])
        XCTAssertEqual(chips.map(\.reason), [.nextOpenGap, .firstSlotNextDay, .lightestDay])
        XCTAssertEqual(chips[0].interval, DateInterval(start: date(12, 2, 14), duration: 1800))
        XCTAssertEqual(chips[1].interval.start, date(12, 3, 9))
        XCTAssertEqual(chips[2].interval.start, date(12, 4, 9)) // Fri Dec 4: lightest day
    }

    func testFullDayIsSkipped() {
        let chips = engine.suggestions(
            title: "Call dentist", tags: [], estimateMinutes: 30, now: now,
            events: todaysMeetings(), plannedMinutesByDay: [date(12, 2): 110])
        XCTAssertEqual(chips.first?.interval.start, date(12, 3, 9))
    }

    func testDeepWorkPrefersMorningWindow() {
        let tomorrowMorning = DateInterval(start: date(12, 3, 9), end: date(12, 3, 10))
        let chips = engine.suggestions(
            title: "Draft budget", tags: [], estimateMinutes: 30, now: date(12, 2, 18),
            events: [tomorrowMorning])
        XCTAssertEqual(chips.first?.interval.start, date(12, 3, 10, 15))
    }

    func testPersonalTasksGoToEvenings() {
        let chips = engine.suggestions(title: "Buy groceries", tags: [], estimateMinutes: nil, now: now, events: todaysMeetings())
        XCTAssertEqual(chips.first?.interval.start, date(12, 2, 17, 30))
    }

    func testErrandsSkipWeekends() {
        let saturday = date(12, 5, 8)
        let chips = engine.suggestions(title: "Call bank", tags: [], estimateMinutes: nil, now: saturday, events: [])
        XCTAssertEqual(chips.first?.interval.start, date(12, 7, 9))
    }

    func testBumpFindsNextFreeSlot() {
        let slot = engine.nextFreeSlot(
            title: "Call dentist", tags: [], estimateMinutes: 30, after: date(12, 2, 14, 5),
            events: todaysMeetings(),
            scheduledTasks: [DateInterval(start: date(12, 2, 14), duration: 1800)])
        XCTAssertEqual(slot?.start, date(12, 2, 16, 15))
    }

    func testCapacity() {
        let c = engine.capacity(on: now, events: todaysMeetings(), plannedMinutes: 330, now: now)
        XCTAssertEqual(c.freeMinutes, 128)
        XCTAssertTrue(c.isOverCapacity)
    }

    func testFreeGaps() {
        let window = DateInterval(start: date(12, 2, 9), end: date(12, 2, 17))
        let gaps = SuggestionEngine.freeGaps(in: window, busy: todaysMeetings(), buffer: 0)
        XCTAssertEqual(gaps.map(\.start), [date(12, 2, 9), date(12, 2, 13, 45), date(12, 2, 16)])
    }

    // MARK: Export

    func testExportRoundTripAndMarkdown() throws {
        let tasks = [
            TaskSnapshot(title: "Call dentist", tags: ["errands"], estimateMinutes: 15,
                         doOn: date(12, 2, 14), doOnHasTime: true, area: "Health", createdAt: date(12, 1)),
            TaskSnapshot(title: "Pay rent", deadline: date(1, 1, year: 2027), recurrence: .monthly(day: 1),
                         createdAt: date(12, 1, 1)),
        ]
        XCTAssertEqual(try Exporter.decodeJSON(Exporter.json(tasks)), tasks)
        let md = Exporter.markdown(tasks, calendar: calendar)
        XCTAssertTrue(md.contains("## Health"))
        XCTAssertTrue(md.contains("- [ ] Call dentist — do on 2026-12-02 14:00 · ~15m · #errands"))
        XCTAssertTrue(md.contains("- [ ] Pay rent — due 2027-01-01 · every month on the 1st"))
    }
}
