import XCTest
@testable import NinebotDebugCore

/// Iteration 2 of the experimental DIS firmware-readback probe (spike).
/// The real-vehicle report (MZ110 2025, 2026-12) showed register reads are
/// answered with command 0x04 + index echo; IAP 0x0B is ignored in app mode.
/// Plan: positive controls 0x33/0xB1 plus a 0x00–0x3F register sweep.
final class ReadbackProbeTests: XCTestCase {
    func testPositiveControlFrames() {
        let steps = NinebotFrames.disReadbackProbeSteps()
        XCTAssertEqual(steps[0].plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x01, 0x33])
        XCTAssertEqual(steps[0].index, 0x33)
        XCTAssertEqual(steps[1].plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x01, 0xB1])
        XCTAssertEqual(steps[1].index, 0xB1)
    }

    func testSweepCoversIndexRangeInOrder() {
        let steps = NinebotFrames.disReadbackProbeSteps()
        XCTAssertEqual(steps.count, 66)
        for (offset, index) in (0x00...0x3F).enumerated() {
            let step = steps[offset + 2]
            XCTAssertEqual(step.index, UInt8(index))
            XCTAssertEqual(step.plain, [0x5A, 0xA5, 0x00, 0x3E, 0x01, 0x01, UInt8(index)])
        }
    }

    /// Safety boundary: iteration 2 sends register reads only — no IAP
    /// BEGIN/WRITE/CRC/RESET (erase risk) and no 0x0B (proven ignored).
    func testProbePlanIsReadOnlyRegisterReads() {
        let forbidden: Set<UInt8> = [
            NinebotFrames.cmdIAPBegin,
            NinebotFrames.cmdIAPWrite,
            NinebotFrames.cmdIAPCRC,
            NinebotFrames.cmdIAPReset,
            NinebotFrames.cmdIAPReadProbe
        ]
        for step in NinebotFrames.disReadbackProbeSteps() {
            XCTAssertEqual(step.command, NinebotFrames.cmdRead)
            XCTAssertFalse(forbidden.contains(step.plain[5]), "probe step \(step.name) sends a non-read command")
            XCTAssertEqual(step.plain[3], NinebotFrames.protocol2BTID)
            XCTAssertEqual(step.plain[4], NinebotFrames.boardDIS)
            XCTAssertFalse(step.name.isEmpty)
        }
        XCTAssertEqual(NinebotFrames.cmdReadResponse, 4)
        XCTAssertEqual(NinebotFrames.probeTimeout, 2)
    }

    func testMatcherAcceptsRealVehicleReadResponse() {
        // Captured on MZ110 2025: read index 0x01 -> cmd 0x04, index echo, empty payload.
        let empty: [UInt8] = [0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x04, 0x01]
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse(empty, index: 0x01))
        // Read response carrying payload.
        let withData: [UInt8] = [0x5A, 0xA5, 0x02, 0x01, 0x3E, 0x04, 0x33, 0xAA, 0xBB]
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse(withData, index: 0x33))
        // Protocol2 command echo and classic cmd+1 remain accepted.
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse([0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x01, 0x1A], index: 0x1A))
        XCTAssertTrue(NinebotFrames.isReadbackProbeResponse([0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x02, 0x1A], index: 0x1A))
    }

    func testMatcherRejectsWrongIndexBoardOrCommand() {
        // A late response for another index must not complete the current step.
        let other: [UInt8] = [0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x04, 0x1A]
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse(other, index: 0x01))
        // Wrong board (TFT).
        let tft: [UInt8] = [0x5A, 0xA5, 0x00, 0x23, 0x3E, 0x04, 0x01]
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse(tft, index: 0x01))
        // Unrelated command.
        let write: [UInt8] = [0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x08, 0x01]
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse(write, index: 0x01))
        // Truncated frame.
        XCTAssertFalse(NinebotFrames.isReadbackProbeResponse([0x5A, 0xA5, 0x00, 0x01, 0x3E, 0x04], index: 0x01))
    }
}