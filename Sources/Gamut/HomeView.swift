import GamutCore
import SwiftUI

/// Weather, what is on the calendar, a timer and how hard the Mac is working.
struct HomeView: View {
    let model: NotchModel

    var body: some View {
        HStack(spacing: 10) {
            WeatherCard(model: model).frame(width: 215)
            VStack(spacing: 10) {
                AgendaCard(model: model)
                TimerCard(model: model)
            }
            .frame(width: 250)
            SystemCard(model: model)
        }
    }
}

// MARK: Weather

private struct WeatherCard: View {
    let model: NotchModel

    var body: some View {
        PageCard(title: "Weather", symbol: "cloud.sun") {
            if let forecast = model.forecast {
                let now = Forecast.describe(forecast.code)
                HStack(alignment: .top) {
                    Text("\(forecast.temperature)°")
                        .font(.system(size: 38, weight: .light))
                    Spacer()
                    Image(systemName: now.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 22))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.label).font(.system(size: 13, weight: .semibold))
                    if let high = forecast.high, let low = forecast.low {
                        Text("H:\(high)° L:\(low)°").foregroundStyle(.white.opacity(0.55))
                    }
                    if let place = model.place { Text(place).foregroundStyle(.white.opacity(0.55)) }
                }
                .font(.system(size: 11))
                Spacer(minLength: 0)
                strip(
                    forecast.hours.prefix(4).enumerated().map { index, hour in
                        (
                            index == 0
                                ? "Now"
                                : hour.time.formatted(.dateTime.hour()),
                            hour.code, "\(hour.temperature)°", nil
                        )
                    })
                strip(
                    forecast.days.prefix(4).enumerated().map { index, day in
                        (
                            index == 0
                                ? "Today" : day.date.formatted(.dateTime.weekday(.abbreviated)),
                            day.code, "\(day.high)°", "\(day.low)°"
                        )
                    })
            } else {
                Spacer()
                Text(model.weatherNote ?? "Loading the forecast…")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
            }
        }
    }

    private func strip(_ cells: [(String, Int, String, String?)]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                VStack(spacing: 3) {
                    Text(cell.0).foregroundStyle(.white.opacity(0.55))
                    Image(systemName: Forecast.describe(cell.1).symbol)
                        .symbolRenderingMode(.multicolor)
                    Text(cell.2).fontWeight(.semibold)
                    if let low = cell.3 { Text(low).foregroundStyle(.white.opacity(0.4)) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .font(.system(size: 10))
    }
}

// MARK: Calendar

private struct AgendaCard: View {
    let model: NotchModel

    var body: some View {
        PageCard(title: "Now", symbol: "calendar") {
            if model.agenda.isEmpty {
                Text(model.calendarNote ?? "Nothing else on your calendar today.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer(minLength: 0)
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { timeline in
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.agenda) { event in row(event, now: timeline.date) }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    @ViewBuilder private func row(_ event: AgendaEvent, now: Date) -> some View {
        let running = Agenda.isRunning(event, at: now)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    if running {
                        Text("\(event.minutesLeft(at: now)) min left").foregroundStyle(
                            T3Status.done)
                    } else {
                        Text(event.start.formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(
                                event.start.timeIntervalSince(now) < 1800
                                    ? Color(hex: 0xF43F5E) : .white.opacity(0.55))
                    }
                }
                .font(.system(size: 11))
                Spacer(minLength: 6)
                if let link = event.meeting, running || event.start.timeIntervalSince(now) < 600 {
                    Button {
                        model.onOpenLink(link)
                    } label: {
                        Label("Join", systemImage: "video.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(T3Status.done))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.notch)
                }
            }
            if running {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(T3Status.done)
                            .frame(width: proxy.size.width * event.progress(at: now))
                    }
                }
                .frame(height: 4)
            }
        }
    }
}

// MARK: Timer

private struct TimerCard: View {
    let model: NotchModel

    var body: some View {
        PageCard(title: "Timer", symbol: "timer") {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let left = model.countdown.remaining(at: timeline.date)
                HStack {
                    Text(Countdown.format(left))
                        .font(.system(size: 24, weight: .medium).monospacedDigit())
                        .foregroundStyle(left == nil ? .white.opacity(0.4) : .white)
                    Spacer()
                    if model.countdown.isIdle {
                        ForEach([5, 15, 25], id: \.self) { minutes in
                            chip("\(minutes)m") { model.startCountdown(Double(minutes) * 60) }
                        }
                    } else {
                        icon(model.countdown.isPaused ? "play.fill" : "pause.fill") {
                            model.toggleCountdownPause()
                        }
                        icon("xmark") { model.resetCountdown() }
                    }
                }
            }
        }
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.notch)
    }

    private func icon(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .frame(width: 26, height: 26)
                .background(Circle().fill(.white.opacity(0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(.notch)
    }
}

// MARK: System

private struct SystemCard: View {
    let model: NotchModel

    private var total: UInt64 { ProcessInfo.processInfo.physicalMemory }

    var body: some View {
        PageCard(title: "System", symbol: "gauge.with.dots.needle.50percent") {
            Spacer(minLength: 0)
            Sparkline(values: model.cpuHistory.values)
                .stroke(Brand.lavender, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                .frame(height: 56)
            HStack(alignment: .top, spacing: 14) {
                gauge(
                    model.cpuLoad, symbol: "cpu", color: Brand.amber, title: "CPU",
                    detail: model.gpuLoad.map { "GPU \(Int(($0 * 100).rounded()))%" })
                gauge(
                    Double(model.memoryUsed) / Double(max(total, 1)), symbol: "memorychip",
                    color: Brand.lavender, title: "Memory",
                    detail: String(
                        format: "%.1f / %.0f GB", Double(model.memoryUsed) / 1_073_741_824,
                        Double(total) / 1_073_741_824))
            }
        }
    }

    private func gauge(
        _ value: Double?, symbol: String, color: Color, title: String, detail: String?
    )
        -> some View
    {
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                Circle().stroke(color.opacity(0.25), lineWidth: 5)
                Circle().trim(from: 0, to: value ?? 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(color)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                if let detail {
                    Text(detail).font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Sparkline: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let step = rect.width / CGFloat(LoadHistory.capacity - 1)
        let left = rect.width - step * CGFloat(values.count - 1)
        for (index, value) in values.enumerated() {
            let point = CGPoint(
                x: left + step * CGFloat(index), y: rect.maxY - rect.height * CGFloat(value))
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}
