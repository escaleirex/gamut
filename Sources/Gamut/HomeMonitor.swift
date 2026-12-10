import AppKit
import CoreLocation
import EventKit
import Foundation
import GamutCore

/// Feeds the home page: system load, the calendar and the forecast. System load is sampled
/// every second all along so its charts are full when the page opens; the calendar and the
/// forecast load only while the page is on screen.
@MainActor
final class HomeMonitor: NSObject, CLLocationManagerDelegate {
    private let model: NotchModel
    private var timer: Timer?
    private var systemTimer: Timer?
    private var ticks: CPUTicks?
    private var weatherAt = Date.distantPast
    private var weatherBusy = false
    private var coordinate: CLLocationCoordinate2D?
    private var locating = false
    private let events = EKEventStore()
    private let locator = CLLocationManager()

    init(model: NotchModel) {
        self.model = model
        super.init()
        locator.delegate = self
        let system = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sampleSystem() }
        }
        system.tolerance = 0.1
        RunLoop.main.add(system, forMode: .common)
        systemTimer = system
        sampleSystem()
    }

    func update() {
        guard model.agentsOpen, model.tab == .home, !model.settings.privacyMode else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        refreshAgenda()
        refreshWeather()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.5
    }

    private var tickCount = 0
    private var samples = 0

    private func tick() {
        tickCount += 1
        if tickCount % 15 == 0 { refreshAgenda() }
        refreshWeather()
    }

    // MARK: System

    private func sampleSystem() {
        guard !model.settings.privacyMode else {
            ticks = nil
            return
        }
        model.loadSampledAt = Date()
        if let now = SystemSampler.cpuTicks() {
            if let ticks {
                let load = now.load(since: ticks)
                model.cpuLoad = load
                model.cpuHistory.add(load)
            }
            ticks = now
        }
        model.gpuLoad = SystemSampler.gpuLoad()
        if let gpu = model.gpuLoad { model.gpuHistory.add(gpu) }
        // Battery and memory move slowly; reading them every few seconds is plenty.
        samples += 1
        if samples % 5 == 1 {
            model.memoryUsed = SystemSampler.memoryUsed() ?? 0
            model.battery = SystemSampler.battery()
        }
    }

    // MARK: Calendar

    private func refreshAgenda() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            loadEvents()
        case .notDetermined:
            // Answered on EventKit's own queue, so the closure must not inherit the main actor.
            let answered: @Sendable (Bool, Error?) -> Void = { [weak self] granted, _ in
                Task { @MainActor in
                    guard let self else { return }
                    if granted {
                        self.loadEvents()
                    } else {
                        self.model.calendarNote = "Allow Calendars in System Settings."
                    }
                }
            }
            events.requestFullAccessToEvents(completion: answered)
        default:
            model.calendarNote = "Allow Calendars in System Settings."
        }
    }

    private func loadEvents() {
        model.calendarNote = nil
        let now = Date()
        let calendar = Calendar.current
        if let month = calendar.dateInterval(of: .month, for: now) {
            let monthEvents = events.events(
                matching: events.predicateForEvents(
                    withStart: month.start, end: month.end, calendars: nil))
            model.busyDays = Set(
                monthEvents.filter { $0.status != .canceled }.flatMap { event in
                    // Every day an event touches, clipped to this month.
                    let first = max(event.startDate, month.start)
                    let last = min(event.endDate.addingTimeInterval(-1), month.end)
                    return stride(from: first, through: last, by: 86_400).map {
                        calendar.component(.day, from: $0)
                    } + [calendar.component(.day, from: last)]
                })
        }
        let end = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let found = events.events(
            matching: events.predicateForEvents(withStart: now, end: end, calendars: nil)
        )
        .filter { !$0.isAllDay && $0.status != .canceled }
        .map {
            AgendaEvent(
                id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event",
                start: $0.startDate, end: $0.endDate,
                meeting: Agenda.meetingLink(in: [$0.url?.absoluteString, $0.location, $0.notes]))
        }
        model.agenda = Agenda.upcoming(found, now: now, limit: 6)
    }

    // MARK: Weather

    private func refreshWeather() {
        guard Date().timeIntervalSince(weatherAt) > 15 * 60, !weatherBusy, !locating else { return }
        if let coordinate {
            fetchWeather(at: coordinate)
        } else {
            switch locator.authorizationStatus {
            case .denied, .restricted:
                model.weatherNote = "Allow Location in System Settings."
            default:
                locating = true
                locator.requestWhenInUseAuthorization()
                locator.requestLocation()
            }
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager, didUpdateLocations l: [CLLocation]
    ) {
        guard let location = l.last else { return }
        Task { @MainActor in
            locating = false
            coordinate = location.coordinate
            let marks = try? await CLGeocoder().reverseGeocodeLocation(location)
            model.place = marks?.first?.locality
            fetchWeather(at: location.coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            locating = false
            weatherAt = Date()  // try again in 15 minutes, not every tick
            model.weatherNote =
                (error as? CLError)?.code == .denied
                ? "Allow Location in System Settings." : "Couldn't find where you are."
        }
    }

    private func fetchWeather(at point: CLLocationCoordinate2D) {
        weatherBusy = true
        let fahrenheit = Locale.current.measurementSystem == .us
        Task {
            defer { weatherBusy = false }
            guard
                let url = Forecast.url(
                    latitude: point.latitude, longitude: point.longitude, fahrenheit: fahrenheit),
                let (data, _) = try? await URLSession.shared.data(from: url),
                let forecast = Forecast(json: data)
            else {
                model.weatherNote = "Couldn't load the forecast."
                return
            }
            weatherAt = Date()
            model.forecast = forecast
            model.weatherNote = nil
        }
    }
}
