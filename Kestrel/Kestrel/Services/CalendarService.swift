import EventKit
import Foundation
import Observation
import SwiftUI

struct CalendarEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    /// Events marked "free" don't block time.
    let isFree: Bool
    let color: Color
}

/// Read-only access to the device's calendars (Google, iCloud and Outlook accounts added in iOS Settings all appear here).
@MainActor
@Observable
final class CalendarService {
    private(set) var hasAccess = false
    private(set) var accessDenied = false
    /// Changes whenever the event store does, so views re-read events.
    private(set) var revision = 0

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        refreshStatus()
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.revision += 1 }
        }
    }

    func refreshStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        hasAccess = status == .fullAccess
        accessDenied = status == .denied || status == .restricted
    }

    func requestAccess() async {
        _ = try? await store.requestFullAccessToEvents()
        refreshStatus()
        revision += 1
    }

    func events(in interval: DateInterval) -> [CalendarEvent] {
        _ = revision
        guard hasAccess else { return [] }
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        return store.events(matching: predicate)
            .map { event in
                CalendarEvent(
                    id: "\(event.eventIdentifier ?? UUID().uuidString)-\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Busy",
                    start: event.startDate,
                    end: event.endDate,
                    isAllDay: event.isAllDay,
                    isFree: event.availability == .free,
                    color: Color(cgColor: event.calendar.cgColor))
            }
            .sorted { $0.start < $1.start }
    }

    /// Timed, non-free events as plain intervals for the suggestion engine.
    func busyIntervals(in interval: DateInterval) -> [DateInterval] {
        events(in: interval)
            .filter { !$0.isAllDay && !$0.isFree && $0.end > $0.start }
            .map { DateInterval(start: $0.start, end: $0.end) }
    }
}
