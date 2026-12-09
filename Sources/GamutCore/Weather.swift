import Foundation

/// The forecast the home page shows, from open-meteo.com: free, no key, only coordinates leave
/// the Mac.
public struct Forecast: Equatable, Sendable {
    public struct Hour: Equatable, Sendable {
        public let time: Date
        public let temperature: Int
        public let code: Int
    }
    public struct Day: Equatable, Sendable {
        public let date: Date
        public let high: Int
        public let low: Int
        public let code: Int
    }

    public let temperature: Int
    public let code: Int
    public let hours: [Hour]
    public let days: [Day]
    public var high: Int? { days.first?.high }
    public var low: Int? { days.first?.low }

    public static func url(latitude: Double, longitude: Double, fahrenheit: Bool) -> URL? {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        parts?.queryItems = [
            .init(name: "latitude", value: String(format: "%.3f", latitude)),
            .init(name: "longitude", value: String(format: "%.3f", longitude)),
            .init(name: "current", value: "temperature_2m,weather_code"),
            .init(name: "hourly", value: "temperature_2m,weather_code"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            .init(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
            .init(name: "forecast_hours", value: "4"),
            .init(name: "forecast_days", value: "4"),
            .init(name: "timezone", value: "auto"),
        ]
        return parts?.url
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature: Double
            let code: Int
            enum CodingKeys: String, CodingKey {
                case temperature = "temperature_2m"
                case code = "weather_code"
            }
        }
        struct Hourly: Decodable {
            let time: [String]
            let temperature: [Double]
            let code: [Int]
            enum CodingKeys: String, CodingKey {
                case time
                case temperature = "temperature_2m"
                case code = "weather_code"
            }
        }
        struct Daily: Decodable {
            let time: [String]
            let code: [Int]
            let high: [Double]
            let low: [Double]
            enum CodingKeys: String, CodingKey {
                case time
                case code = "weather_code"
                case high = "temperature_2m_max"
                case low = "temperature_2m_min"
            }
        }
        let offset: Int
        let current: Current
        let hourly: Hourly
        let daily: Daily
        enum CodingKeys: String, CodingKey {
            case offset = "utc_offset_seconds"
            case current, hourly, daily
        }
    }

    public init?(json: Data) {
        guard let r = try? JSONDecoder().decode(Response.self, from: json) else { return nil }
        let zone = TimeZone(secondsFromGMT: r.offset) ?? .current
        let hourFormat = DateFormatter()
        hourFormat.dateFormat = "yyyy-MM-dd'T'HH:mm"
        hourFormat.timeZone = zone
        hourFormat.locale = Locale(identifier: "en_US_POSIX")
        let dayFormat = DateFormatter()
        dayFormat.dateFormat = "yyyy-MM-dd"
        dayFormat.timeZone = zone
        dayFormat.locale = Locale(identifier: "en_US_POSIX")
        temperature = Int(r.current.temperature.rounded())
        code = r.current.code
        hours = zip(r.hourly.time, zip(r.hourly.temperature, r.hourly.code))
            .compactMap { time, rest in
                hourFormat.date(from: time).map {
                    Hour(time: $0, temperature: Int(rest.0.rounded()), code: rest.1)
                }
            }
        days = (0..<r.daily.time.count).compactMap { i in
            guard i < r.daily.code.count, i < r.daily.high.count,
                i < r.daily.low.count,
                let date = dayFormat.date(from: r.daily.time[i])
            else { return nil }
            return Day(
                date: date, high: Int(r.daily.high[i].rounded()),
                low: Int(r.daily.low[i].rounded()), code: r.daily.code[i])
        }
    }

    /// WMO weather code → an SF Symbol and a word.
    public static func describe(_ code: Int) -> (symbol: String, label: String) {
        switch code {
        case 0: ("sun.max.fill", "Clear")
        case 1, 2: ("cloud.sun.fill", "Partly cloudy")
        case 3: ("cloud.fill", "Cloudy")
        case 45, 48: ("cloud.fog.fill", "Fog")
        case 51...57: ("cloud.drizzle.fill", "Drizzle")
        case 61...67: ("cloud.rain.fill", "Rain")
        case 71...77, 85, 86: ("cloud.snow.fill", "Snow")
        case 80...82: ("cloud.heavyrain.fill", "Showers")
        case 95...99: ("cloud.bolt.rain.fill", "Thunderstorm")
        default: ("cloud.fill", "Cloudy")
        }
    }
}
