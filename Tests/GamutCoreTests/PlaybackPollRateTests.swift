import Foundation
import Testing

@testable import GamutCore

@Test func playbackPollsForPausedNativePlayersAndSourcesWithoutNotifications() {
    #expect(
        PlaybackPollRate.resolve(
            nativePlaying: false, nativePaused: false, extraSourcesRunning: false) == nil)
    #expect(
        PlaybackPollRate.resolve(
            nativePlaying: true, nativePaused: true, extraSourcesRunning: true) == nil)
    #expect(
        PlaybackPollRate.resolve(
            nativePlaying: false, nativePaused: true, extraSourcesRunning: true)
            == .pausedNativePlayer)
    #expect(
        PlaybackPollRate.resolve(
            nativePlaying: false, nativePaused: false, extraSourcesRunning: true) == .extraSources)
}

@Suite struct CiderPollTests {
    @Test func ciderIsPolledEvenWhilePlaying() {
        #expect(
            PlaybackPollRate.resolve(
                nativePlaying: true, nativePaused: false, extraSourcesRunning: false,
                ciderRunning: true) == .cider)
        #expect(PlaybackPollRate.cider.interval == 2)
    }

    @Test func ciderCommandsAreJSONPosts() throws {
        let request = try #require(CiderPlayback.request("next", token: "t", post: true))
        #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
        #expect(request.httpBody == Data("{}".utf8))
        #expect(request.value(forHTTPHeaderField: "apptoken") == "t")
    }
}
