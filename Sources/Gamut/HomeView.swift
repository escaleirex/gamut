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
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(Countdown.format(left))
                            .font(.system(size: 34, weight: .light).monospacedDigit())
                            .foregroundStyle(left == nil ? .white.opacity(0.35) : .white)
                        Spacer()
                        if !model.countdown.isIdle {
                            icon(model.countdown.isPaused ? "play.fill" : "pause.fill") {
                                model.toggleCountdownPause()
                            }
                            icon("xmark") { model.resetCountdown() }
                        }
                    }
                    let length = max(model.countdown.length, 1)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.18))
                            Capsule().fill(Brand.sky)
                                .frame(
                                    width: proxy.size.width
                                        * (model.countdown.isIdle
                                            ? 0 : min(1, max(0, 1 - (left ?? 0) / length))))
                        }
                    }
                    .frame(height: 4)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        ForEach([5, 15, 25, 45], id: \.self) { minutes in
                            chip("\(minutes) min") {
                                model.startCountdown(Double(minutes) * 60)
                            }
                        }
                    }
                }
            }
        }
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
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
            LoadChart(
                title: "CPU", value: model.cpuLoad, values: model.cpuHistory.values,
                color: Brand.amber)
            LoadChart(
                title: "GPU", value: model.gpuLoad, values: model.gpuHistory.values,
                color: Brand.lavender)
            HStack(alignment: .top, spacing: 14) {
                memory
                if let battery = model.battery { batteryBar(battery) }
            }
        }
    }

    private var memory: some View {
        let fraction = Double(model.memoryUsed) / Double(max(total, 1))
        return meter(
            "Memory",
            String(
                format: "%.1f / %.0f GB", Double(model.memoryUsed) / 1_073_741_824,
                Double(total) / 1_073_741_824),
            fraction: fraction, color: Brand.sky)
    }

    private func batteryBar(_ battery: BatteryState) -> some View {
        meter(
            battery.charging ? "Battery ⚡︎" : "Battery",
            "\(Int((battery.level * 100).rounded()))% · \(battery.detail)",
            fraction: battery.level,
            color: battery.level <= 0.2 && !battery.charging ? Color(hex: 0xF43F5E) : T3Status.done)
    }

    private func meter(_ title: String, _ value: String, fraction: Double, color: Color)
        -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 4)
                Text(value).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 10))
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.12))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color)
                            .frame(width: geo.size.width * min(1, max(0, fraction)))
                    }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One metric: its name and current percentage over a filled history curve.
private struct LoadChart: View {
    let title: String
    let value: Double?
    let values: [Double]
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(color)
            }
            ZStack {
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                LoadCurve(values: values, closed: true)
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.45), color.opacity(0)], startPoint: .top,
                            endPoint: .bottom))
                LoadCurve(values: values, closed: false)
                    .stroke(
                        color,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
        }
    }
}

/// A smoothed history line, right-aligned so new samples slide in from the edge.
/// `closed` drops to the baseline so the area underneath can be filled.
private struct LoadCurve: Shape {
    let values: [Double]
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let step = rect.width / CGFloat(LoadHistory.capacity - 1)
        let left = rect.width - step * CGFloat(values.count - 1)
        let inset: CGFloat = 2
        let points = values.enumerated().map { index, value in
            CGPoint(
                x: left + step * CGFloat(index),
                y: rect.maxY - inset - (rect.height - 2 * inset) * CGFloat(value))
        }
        path.move(to: points[0])
        for index in 1..<points.count {
            let mid = CGPoint(
                x: (points[index - 1].x + points[index].x) / 2,
                y: (points[index - 1].y + points[index].y) / 2)
            path.addQuadCurve(to: mid, control: points[index - 1])
        }
        path.addLine(to: points[points.count - 1])
        if closed {
            path.addLine(to: CGPoint(x: points[points.count - 1].x, y: rect.maxY))
            path.addLine(to: CGPoint(x: points[0].x, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
