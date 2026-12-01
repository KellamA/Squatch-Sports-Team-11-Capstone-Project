//
//  ShotMessageInboxTests.swift
//  Squatch Sports Basketball Training WatchOS CompanionTests
//
//  Shots sent between iPhone and watch (#19): every tap counts once, even the same code twice
//  in a row, and a message delivered twice is not counted twice.
//

import Foundation
import Testing
@testable import Squatch_Sports_Basketball_Training_WatchOS_Companion

struct ShotMessageInboxTests {
    @Test func twoIdenticalShotsInARowAreTwoEvents() {
        var inbox = ShotMessageInbox()
        let first = inbox.receive(ShotMessageInbox.fields(value: 1))
        let second = inbox.receive(ShotMessageInbox.fields(value: 1))
        #expect(first?.value == 1)
        #expect(second?.value == 1)
        #expect(first != nil && second != nil && first != second)
    }

    @Test func aMessageDeliveredTwiceCountsOnce() {
        var inbox = ShotMessageInbox()
        let message = ShotMessageInbox.fields(value: 2)
        #expect(inbox.receive(message)?.value == 2)
        #expect(inbox.receive(message) == nil)
    }

    @Test func aMessageWithoutAnIDIsAlwaysCounted() {
        // An older app version sends only the code.
        var inbox = ShotMessageInbox()
        let message: [String: Any] = ["type": "sendValue", "value": 1]
        #expect(inbox.receive(message)?.value == 1)
        #expect(inbox.receive(message)?.value == 1)
    }

    @Test func aMessageWithABadIDIsCountedLikeAnOldOne() {
        var inbox = ShotMessageInbox()
        let message: [String: Any] = ["value": 0, "id": "not-a-uuid"]
        #expect(inbox.receive(message)?.value == 0)
        #expect(inbox.receive(message)?.value == 0)
    }

    @Test func aMessageWithoutACodeIsIgnored() {
        var inbox = ShotMessageInbox()
        #expect(inbox.receive(["id": UUID().uuidString]) == nil)
        #expect(inbox.receive(["value": "1", "id": UUID().uuidString]) == nil)
    }

    @Test func aFullDrillStaysInSync() {
        // Five spots of five shots, with every shot also delivered a second time.
        var inbox = ShotMessageInbox()
        let sent = (0..<25).map { ShotMessageInbox.fields(value: [1, 1, 0, 2, 1][$0 % 5]) }
        var received: [Int] = []
        for message in sent {
            for _ in 0..<2 {
                if let shot = inbox.receive(message) { received.append(shot.value) }
            }
        }
        #expect(received == sent.compactMap { $0[ShotMessageInbox.valueKey] as? Int })
        #expect(received.count == 25)
    }

    @Test func onlyRecentIDsAreRemembered() {
        var inbox = ShotMessageInbox(capacity: 2)
        let a = ShotMessageInbox.fields(value: 1)
        #expect(inbox.receive(a) != nil)
        #expect(inbox.receive(ShotMessageInbox.fields(value: 1)) != nil)
        #expect(inbox.receive(ShotMessageInbox.fields(value: 1)) != nil)
        // `a` has dropped out of the two remembered IDs.
        #expect(inbox.receive(a) != nil)
    }
}
