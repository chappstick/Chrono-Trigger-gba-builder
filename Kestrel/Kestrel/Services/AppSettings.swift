import Foundation
import Observation
import KestrelCore

@Observable
final class AppSettings {
    var rhythm: RhythmPresets {
        didSet { if let data = try? JSONEncoder().encode(rhythm) { defaults.set(data, forKey: Keys.rhythm) } }
    }

    /// Focus timer is optional and stays hidden until turned on.
    var focusEnabled: Bool {
        didSet { defaults.set(focusEnabled, forKey: Keys.focusEnabled) }
    }

    var focusMinutes: Int {
        didSet { defaults.set(focusMinutes, forKey: Keys.focusMinutes) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Keys {
        static let rhythm = "rhythm"
        static let focusEnabled = "focusEnabled"
        static let focusMinutes = "focusMinutes"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.rhythm),
           let saved = try? JSONDecoder().decode(RhythmPresets.self, from: data) {
            rhythm = saved
        } else {
            rhythm = RhythmPresets()
        }
        focusEnabled = defaults.bool(forKey: Keys.focusEnabled)
        let minutes = defaults.integer(forKey: Keys.focusMinutes)
        focusMinutes = minutes > 0 ? minutes : 25
    }

    func engine(calendar: Calendar = .current) -> SuggestionEngine {
        SuggestionEngine(calendar: calendar, rhythm: rhythm)
    }
}
