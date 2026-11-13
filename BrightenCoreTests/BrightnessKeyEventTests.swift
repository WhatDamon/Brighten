import Testing
@testable import BrightenCore

struct BrightnessKeyEventTests {
    @Test func systemDefinedBrightnessFixturesDecodeDownRepeatAndRelease() throws {
        let down = try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00020a00, timestamp: 41))
        #expect(down.direction == .up)
        #expect(down.phase == .down)
        #expect(!down.isRepeat)
        #expect(down.source == .systemDefined)
        #expect(down.timestamp == 41)
        let repeating = try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00030a01))
        #expect(repeating.direction == .down)
        #expect(repeating.isRepeat)
        let up = try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00030b00))
        #expect(up.phase == .up)
    }

    @Test func rawFunctionAndNativeBrightnessKeysDecodeBothDirections() throws {
        for (key, up, source) in [(122, false, BrightnessKeyEvent.Source.function), (120, true, .function),
                                  (144, true, .rawMedia), (145, false, .rawMedia),
                                  (107, false, .function), (113, true, .function)] {
            let event = try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: Int64(key), isRepeat: true))
            #expect((event.direction == .up) == up)
            #expect(event.source == source)
            #expect(event.isRepeat)
            #expect(BrightnessKeyEvent.decode(rawType: 11, keyCode: Int64(key))?.phase == .up)
        }
    }

    @Test func unrelatedVolumeAndMalformedEventsPassWithoutDecoding() {
        #expect(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00000a00) == nil)
        #expect(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00070a00) == nil)
        #expect(BrightnessKeyEvent.decode(rawType: 14, subtype: 7, data1: 0x00020a00) == nil)
        #expect(BrightnessKeyEvent.decode(rawType: 14, subtype: 8, data1: 0x00020900) == nil)
        #expect(BrightnessKeyEvent.decode(rawType: 10, keyCode: 123) == nil)
        #expect(BrightnessKeyEvent.decode(rawType: 12, keyCode: 122) == nil)
    }

    @Test func modifierPolicyPreservesSystemShortcutsAndFineStepping() throws {
        func event(_ flags: BrightnessKeyEvent.Modifiers) throws -> BrightnessKeyEvent {
            try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: 120, modifiers: flags))
        }
        #expect(try event([]).allowsHandling)
        #expect(try event(.shift).allowsHandling)
        #expect(try !event(.shift).isFine)
        #expect(try !event(.option).allowsHandling)
        #expect(try !event(.command).allowsHandling)
        #expect(try !event(.control).allowsHandling)
        #expect(try event([.option, .shift]).allowsHandling)
        #expect(try event([.option, .shift]).isFine)
        #expect(try !event([.command, .option, .shift]).allowsHandling)
    }
}
