import Testing
@testable import BrightenCore

struct DisplayEffectsPolicyTests {
    @Test func coldEDRCanRequestBoundedHeadroomBeforeItIsActive() {
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1, potential: 2.5, warmingUp: true) == 1.12)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 1.08, current: 1, potential: 1.1, warmingUp: true) == 1.08)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1, potential: 1.06, warmingUp: true) == 1.06)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1, potential: 1.05, warmingUp: true) == nil)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1, potential: 2.5, warmingUp: false) == nil)
    }

    @Test func activeEDRUsesLiveHeadroomAndNeutralCanStayAlive() {
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1.4, potential: 3, warmingUp: true) == 1.4)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1.2, potential: 3, warmingUp: false) == 1.2)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 4, current: 3, potential: 2, warmingUp: false) == 2)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 1, current: 1, potential: 2, warmingUp: false) == 1)
        #expect(DisplayEffectsPolicy.edrFactor(requested: 20, current: 30, potential: 30, warmingUp: false) == 16)
        for invalid in [Double.nan, .infinity, -.infinity] {
            #expect(DisplayEffectsPolicy.edrFactor(requested: invalid, current: 1, potential: 2, warmingUp: true) == nil)
            #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: invalid, potential: 2, warmingUp: true) == nil)
            #expect(DisplayEffectsPolicy.edrFactor(requested: 2, current: 1, potential: invalid, warmingUp: true) == nil)
        }
    }

    @Test func externalHDRReadinessUsesLivePreferenceAndPotential() {
        #expect(DisplayEffectsPolicy.hdrReady(preference: true, potential: 2))
        #expect(!DisplayEffectsPolicy.hdrReady(preference: false, potential: 2))
        #expect(!DisplayEffectsPolicy.hdrReady(preference: true, potential: 1.05))
        #expect(!DisplayEffectsPolicy.hdrReady(preference: true, potential: .nan))
        #expect(!DisplayEffectsPolicy.hdrReady(preference: true, potential: .infinity))
    }
}
