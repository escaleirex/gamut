import Foundation

public struct AgendaEvent: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    /// A video-call link found in the event, if it has one.
    public let meeting: URL?

    public init(id: String, title: String, start: Date, end: Date, meeting: URL? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.meeting = meeting
    }

    public func minutesLeft(at now: Date) -> Int {
        max(0, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
    }

    public func progress(at now: Date) -> Double {
        let span = end.timeIntervalSince(start)
        return span > 0 ? min(1, max(0, now.timeIntervalSince(start) / span)) : 0
    }
}

public enum Agenda {
    /// The event happening now and the ones after it, soonest first, `limit` in all.
    public static func upcoming(_ events: [AgendaEvent], now: Date, limit: Int = 2)
        -> [AgendaEvent]
    {
        Array(events.filter { $0.end > now }.sorted { $0.start < $1.start }.prefix(limit))
    }

    public static func isRunning(_ event: AgendaEvent, at now: Date) -> Bool {
        event.start <= now && now < event.end
    }

    /// The first video-call link in any of the texts (location, notes, URL).
    public static func meetingLink(in texts: [String?]) -> URL? {
        let pattern =
            #"https://([a-z0-9-]+\.)?(zoom\.us|zoom\.com|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|whereby\.com|around\.co)/[^\s<>"')]+"#
        for text in texts.compactMap({ $0 }) {
            if let range = text.range(
                of: pattern, options: [.regularExpression, .caseInsensitive]),
                let url = URL(string: String(text[range]))
            {
                return url
            }
        }
        return nil
    }
}
