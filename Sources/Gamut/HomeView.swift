import GamutCore
import SwiftUI

/// The cards the user picked — by default weather, the calendar, a timer and how hard the Mac
/// is working — in columns. In edit mode they can be dragged, resized, removed and added back.
struct HomeView: View {
    let model: NotchModel

    private var tiles: [HomeTile] { model.settings.homeLayout }
    private var hidden: [HomeWidget] {
        HomeWidget.allCases.filter { widget in !tiles.contains { $0.widget == widget } }
    }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(HomeLayout.columns(tiles), id: \.first?.widget) { column in
                VStack(spacing: 10) {
                    ForEach(column, id: \.widget) { HomeTileView(model: model, tile: $0) }
                }
                .frame(maxWidth: .infinity)
            }
            if model.homeEditing, !hidden.isEmpty {
                AddWidgets(model: model, widgets: hidden).frame(width: 150)
            }
        }
        .overlay {
            if tiles.isEmpty, !model.homeEditing {
                Text("Your home is empty. Customize it to add cards.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .animation(.smooth(duration: 0.3), value: tiles)
        .animation(.smooth(duration: 0.25), value: model.homeEditing)
        .onDisappear { model.homeEditing = false }
    }
}

/// One card; in edit mode it can be dragged onto another, resized or removed.
private struct HomeTileView: View {
    let model: NotchModel
    let tile: HomeTile
    @State private var targeted = false

    private var editing: Bool { model.homeEditing }

    @ViewBuilder private var card: some View {
        switch tile.widget {
        case .weather: WeatherCard(model: model)
        case .calendar: CalendarCard(model: model)
        case .timer: TimerCard(model: model)
        case .system: SystemCard(model: model)
        }
    }

    private func change(_ edit: (inout [HomeTile]) -> Void) {
        var tiles = model.settings.homeLayout
        edit(&tiles)
        model.settings.homeLayout = tiles
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let base =
            card
            .opacity(editing ? 0.55 : 1)
            .allowsHitTesting(!editing)
            .overlay {
                if editing {
                    shape.strokeBorder(
                        Brand.lavender.opacity(targeted ? 1 : 0.6),
                        style: StrokeStyle(lineWidth: targeted ? 2 : 1, dash: [5, 4]))
                }
            }
            .overlay(alignment: .topTrailing) {
                if editing {
                    HStack(spacing: 6) {
                        control(
                            tile.tall
                                ? "arrow.down.right.and.arrow.up.left"
                                : "arrow.up.left.and.arrow.down.right",
                            help: tile.tall ? "Half height" : "Full height"
                        ) {
                            change { tiles in
                                if let index = tiles.firstIndex(of: tile) {
                                    tiles[index].tall.toggle()
                                }
                            }
                        }
                        control("minus", help: "Remove \(tile.widget.title)") {
                            change { $0.removeAll { $0.widget == tile.widget } }
                        }
                    }
                    .padding(8)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        if editing, !model.renderingStill {
            base
                .contentShape(shape)
                .draggable(tile.widget.rawValue) {
                    Label(tile.widget.title, systemImage: tile.widget.symbol)
                        .font(.system(size: 12, weight: .semibold)).padding(8)
                }
                .dropDestination(for: String.self) { items, _ in
                    guard let dragged = items.first.flatMap(HomeWidget.init(rawValue:)) else {
                        return false
                    }
                    change { $0 = HomeLayout.moving(dragged, to: tile.widget, in: $0) }
                    return true
                } isTargeted: {
                    targeted = $0
                }
                .help("Drag onto another card to move it")
        } else {
            base
        }
    }

    private func control(_ symbol: String, help: String, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color(white: 0.22)))
                .overlay(Circle().strokeBorder(.white.opacity(0.15)))
                .contentShape(Circle())
        }
        .buttonStyle(.notch)
        .help(help)
    }
}

/// The cards that are off the home page, one click from coming back.
private struct AddWidgets: View {
    let model: NotchModel
    let widgets: [HomeWidget]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Add").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.bottom, 2)
            ForEach(widgets, id: \.self) { widget in
                Button {
                    model.settings.homeLayout.append(HomeTile(widget, tall: widget != .timer))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: widget.symbol).frame(width: 16)
                        Text(widget.title)
                        Spacer(minLength: 0)
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Brand.lavender)
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(.white.opacity(0.07))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.notch)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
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

/// This month at a glance (days with events get a dot), or what is left on today's calendar.
private struct CalendarCard: View {
    let model: NotchModel

    private var showsToday: Bool { model.settings.calendarShowsToday }

    var body: some View {
        PageCard(
            title: showsToday ? "Today" : Date().formatted(.dateTime.month(.wide)),
            symbol: "calendar"
        ) {
            if showsToday { today } else { MonthView(busyDays: model.busyDays) }
        } accessory: {
            // Edit mode puts its own buttons in this corner.
            if !model.homeEditing {
                HStack(spacing: 0) {
                    mode("Month", selected: !showsToday)
                    mode("Today", selected: showsToday)
                }
                .padding(2)
                .background(Capsule().fill(.white.opacity(0.08)))
            }
        }
    }

    private func mode(_ title: String, selected: Bool) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) {
                model.settings.calendarShowsToday = title == "Today"
            }
        } label: {
            Text(title).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.5))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(.white.opacity(selected ? 0.18 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.notch)
    }

    @ViewBuilder private var today: some View {
        if model.agenda.isEmpty {
            Text(model.calendarNote ?? "Nothing else on your calendar today.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            Spacer(minLength: 0)
        } else {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                PageScroll(still: model.renderingStill) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.agenda) { event in row(event, now: timeline.date) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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

/// The month as a wall calendar: today filled, days with events dotted, weekends dimmer.
private struct MonthView: View {
    let busyDays: Set<Int>

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let calendar = Calendar.current
            let today = calendar.component(.day, from: timeline.date)
            let weekend: Set<Int> = [1, 7]  // Sunday and Saturday, as `weekday` numbers
            Grid(horizontalSpacing: 0, verticalSpacing: 1) {
                GridRow {
                    ForEach(Array(MonthGrid.weekdaySymbols().enumerated()), id: \.offset) {
                        Text($0.element).font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.4))
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(Array(MonthGrid.weeks(of: timeline.date).enumerated()), id: \.offset) {
                    _, week in
                    GridRow {
                        ForEach(Array(week.enumerated()), id: \.offset) { column, day in
                            cell(
                                day, today: day == today,
                                weekend: weekend.contains(
                                    (calendar.firstWeekday - 1 + column) % 7 + 1))
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private func cell(_ day: Int?, today: Bool, weekend: Bool) -> some View {
        if let day {
            // Rows shrink to fit a half-height card; the today circle may overhang them a little.
            Text("\(day)")
                .font(.system(size: 10, weight: today ? .bold : .medium).monospacedDigit())
                .foregroundStyle(today ? .black : .white.opacity(weekend ? 0.45 : 0.85))
                .frame(maxWidth: .infinity, minHeight: 11, maxHeight: .infinity)
                .background {
                    if today { Circle().fill(Brand.lavender).frame(width: 18, height: 18) }
                }
                .overlay {
                    if busyDays.contains(day), !today {
                        Circle().fill(Brand.lavender).frame(width: 3, height: 3).offset(y: 8)
                    }
                }
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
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
                .glassSurface(Capsule(), fallback: 0.12)
                .contentShape(Capsule())
        }
        .buttonStyle(.notch)
    }

    private func icon(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .frame(width: 26, height: 26)
                .glassSurface(Circle(), fallback: 0.12)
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
            // Redrawn every display frame so the curves glide between the one-second samples.
            TimelineView(.animation(paused: model.renderingStill)) { timeline in
                let phase =
                    model.renderingStill
                    ? 1 : min(1, max(0, timeline.date.timeIntervalSince(model.loadSampledAt)))
                VStack(spacing: 8) {
                    LoadChart(
                        title: "CPU", value: model.cpuLoad, values: model.cpuHistory.values,
                        phase: phase, color: Brand.amber)
                    LoadChart(
                        title: "GPU", value: model.gpuLoad, values: model.gpuHistory.values,
                        phase: phase, color: Brand.lavender)
                }
            }
            // Side by side when the card is wide enough, stacked in a narrow column.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) { meters }
                VStack(spacing: 8) { meters }
            }
        }
    }

    @ViewBuilder private var meters: some View {
        memory
        if let battery = model.battery { batteryBar(battery) }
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
                Text(title).foregroundStyle(.white.opacity(0.55)).fixedSize()
                Spacer(minLength: 4)
                Text(value).monospacedDigit().lineLimit(1).fixedSize()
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
    /// How far, 0...1, the newest sample has slid in from the right edge.
    let phase: Double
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
                LoadCurve(values: values, phase: phase, closed: true)
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.45), color.opacity(0)], startPoint: .top,
                            endPoint: .bottom))
                LoadCurve(values: values, phase: phase, closed: false)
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

/// A smoothed history line, right-aligned; it scrolls left as `phase` goes 0...1 so the
/// newest sample glides in from beyond the right edge. `closed` drops to the baseline so the
/// area underneath can be filled.
private struct LoadCurve: Shape {
    let values: [Double]
    let phase: Double
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        // One step wider than the samples so the oldest one is already off the left edge
        // when it is dropped.
        let step = rect.width / CGFloat(LoadHistory.capacity - 2)
        let left = rect.width - step * CGFloat(values.count - 1) + step * (1 - phase)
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
