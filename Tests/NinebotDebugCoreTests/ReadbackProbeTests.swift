import XCTest
@testable import NinebotDebugCore

/// Experimental DIS firmware-readback probe (spike): pins the probe frames
/// byte-for-byte and the safety boundary (read-shaped commands only).
final class ReadbackProbeTests: XCTestCase {
    func testRegisterReadProbeFrames() {
        let steps = NinebotFrames.disReadbackProbeSteps()
        XCTAssertEqual(steps[0].plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x01, 0x01])
        XCTAssertEqual(steps[1].plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x01, 0x1A])
    }

    func testIAPReadProbeFrames() {
        let steps = NinebotFrames.disReadbackProbeSteps()
        // offset=0 (LE32) + length=128 (LE32)
        XCTAssertEqual(steps[2].plain,
                       [0x5A, 0xA5, 0x08, 0x3E, 0x01, 0x0B, 0x00,
                        0x00, 0x00, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00])
        // length=128 (LE32) only
        XCTAssertEqual(steps[3].plain,
                       [0x5A, 0xA5, 0x04, 0x3E, 0x01, 0x0B, 0x00,
                        0x80, 0x00, 0x00, 0x00])
        // empty payload
        XCTAssertEqual(steps[4].plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x0B, 0x00])
    }

    func testProbeStepCommandsAndNames() {
        let steps = NinebotFrames.disReadbackProbeSteps()
        XCTAssertEqual(steps.count, 5)
        XCTAssertEqual(steps.map { $0.command }, [1, 1, 11, 11, 11])
        XCTAssertEqual(NinebotFrames.cmdRead, 1)
        XCTAssertEqual(NinebotFrames.cmdIAPReadProbe, 11)
        XCTAssertEqual(NinebotFrames.probeTimeout, 2)
        XCTAssertEqual(Set(steps.map { $0.name }).count, steps.count)
        XCTAssertFalse(steps.contains { $0.name.isEmpty })
    }

    /// Safety boundary: the probe must never send IAP BEGIN/WRITE/CRC/RESET
    /// (BEGIN may erase the flash app region) and must only target the DIS board.
    func testProbeStepsAreReadOnlyAndTargetDIS() {
        let forbidden: Set<UInt8> = [
            NinebotFrames.cmdIAPBegin,
            NinebotFrames.cmdIAPWrite,
            NinebotFrames.cmdIAPCRC,
            NinebotFrames.cmdIAPReset
        ]
        for step in NinebotFrames.disReadbackProbeSteps() {
            XCTAssertFalse(forbidden.contains(step.plain[5]), "probe step \(step.name) sends a write/erase command")
            XCTAssertEqual(step.plain[3], NinebotFrames.protocol2BTID)
            XCTAssertEqual(step.plain[4], NinebotFrames.boardDIS)
            XCTAssertEqual(step.plain[5], step.command)
        }
    }

    func testProbeResponseMatcher() {
        // DIS board echoes the request command (protocol2 style).
        let echo: [UInt8] = [0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x01, 0x00]
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse(echo, command: NinebotFrames.cmdRead))
        // Classic Ninebot read response uses command + 1.
        let readReply: [UInt8] = [0x5A, 0xA5, 0x02, 0x01, 0x3E, 0x02, 0x1A, 0xAA, 0xBB]
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse(readReply, command: NinebotFrames.cmdRead))
        // IAP probe echo with payload.
        let iapEcho: [UInt8] = [0x5A, 0xA5, 0x04, 0x01, 0x3E, 0x0B, 0x00, 0x01, 0x02, 0x03, 0x04]
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse(iapEcho, command: NinebotFrames.cmdIAPReadProbe))
        // Wrong board (TFT) is not a probe response.
        let tft: [UInt8] = [0x5A, 0xA5, 0x00, 0x23, 0x3E, 0x01, 0x00]
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse(tft, command: NinebotFrames.cmdRead))
        // Unrelated command is not a probe response.
        let write: [UInt8] = [0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x08, 0x00]
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse(write, command: NinebotFrames.cmdRead))
        // Truncated frame is not a probe response.
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse([0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x01],
                                                             command: NinebotFrames.cmdRead))
    }
}