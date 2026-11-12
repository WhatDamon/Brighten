import Foundation
import Testing
@testable import BrightenCore

struct BrightnessReadTokenTests {
    @Test func onlyAnIdleUnchangedDisplayCanAdoptAReadback() {
        let topology = UUID()
        let read = BrightnessReadToken(topology: topology, request: 12)
        #expect(read.canAdopt(current: read, hasOutstandingWrite: false))
        #expect(!read.canAdopt(current: read, hasOutstandingWrite: true))
        #expect(!read.canAdopt(
            current: BrightnessReadToken(topology: topology, request: 13), hasOutstandingWrite: false
        ))
        #expect(!read.canAdopt(
            current: BrightnessReadToken(topology: UUID(), request: 12), hasOutstandingWrite: false
        ))
    }
}
