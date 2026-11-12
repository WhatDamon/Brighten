/// The profile chain across a mode change. The system can replace gamma when
/// entering/exiting HDR even before Brighten writes a software brightness table.
public struct DisplayEffectsHDRCalibration: Sendable {
    public let uuid: String
    public let sdrBaseline: DisplayTransferTable
    public let hdrNeutral: DisplayTransferTable

    public init(uuid: String, sdrBaseline: DisplayTransferTable, hdrNeutral: DisplayTransferTable) {
        self.uuid = uuid
        self.sdrBaseline = sdrBaseline
        self.hdrNeutral = hdrNeutral
    }

    public func ownsBeforeModeReset(current: DisplayTransferTable, softwareOutput: DisplayTransferTable?) -> Bool {
        current.isApproximatelyEqual(to: softwareOutput ?? hdrNeutral)
    }

    public func restorationTable(displayUUID: String?, hdrMode: Bool?, current: DisplayTransferTable) -> DisplayTransferTable? {
        guard displayUUID == uuid, hdrMode == false, current.isApproximatelyEqual(to: hdrNeutral) else { return nil }
        return sdrBaseline
    }
}
