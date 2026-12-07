import XCTest
@testable import NinebotDebugCore

final class LightingProtocolTests: XCTestCase {
    func testDefaults() {
        let settings = LightingProtocol.defaults()
        XCTAssertEqual(settings.parking.zone, LightingProtocol.parking)
        XCTAssertEqual(settings.parking.mode, LightingProtocol.breathing)
        XCTAssertEqual(settings.parking.rgb, 0xFFFF69B4)
        XCTAssertEqual(settings.running.zone, LightingProtocol.running)
        XCTAssertEqual(settings.running.mode, LightingProtocol.solid)
        XCTAssertEqual(settings.running.rgb, 0xFF87CEFA)
    }

    func testSetRequestLayout() {
        let frame = LightingProtocol.setRequest(LightingProtocol.defaults())
        XCTAssertEqual(frame, [
            0x5A, 0xA5, 10, 0x3E, 0x01, 0x70, 0xF1,
            2, 2, 255, 105, 180, 0, 135, 206, 250, 0xA5
        ])
    }

    func testReadRequest() {
        XCTAssertEqual(LightingProtocol.readRequest(), [0x5A, 0xA5, 0, 0x3E, 0x01, 0x70, 0xF1])
    }

    func testParseReply() throws {
        let reply: [UInt8] = [
            0x5A, 0xA5, 10, 0x01, 0x3E, 0x71, 0xF1,
            2, 1, 10, 20, 30, 2, 40, 50, 60, 0xA5
        ]
        XCTAssertTrue(LightingProtocol.isReply(reply))
        let settings = try LightingProtocol.readSettings(reply)
        XCTAssertEqual(settings.parking.mode, LightingProtocol.strobe)
        XCTAssertEqual(settings.parking.red, 10)
        XCTAssertEqual(settings.parking.green, 20)
        XCTAssertEqual(settings.parking.blue, 30)
        XCTAssertEqual(settings.running.mode, LightingProtocol.breathing)
        XCTAssertEqual(settings.running.red, 40)
    }

    func testRejectsInvalidReply() {
        let bad: [UInt8] = [
            0x5A, 0xA5, 10, 0x01, 0x3E, 0x71, 0xF1,
            3, 0, 0, 0, 0, 0, 0, 0, 0, 0xA5
        ]
        XCTAssertFalse(LightingProtocol.isReply(bad))
        XCTAssertThrowsError(try LightingProtocol.readSettings(bad))
    }

    func testReplaceSingleZone() {
        let base = LightingProtocol.defaults()
        let parking = LightingProtocol.State(zone: LightingProtocol.parking,
                                             mode: LightingProtocol.solid,
                                             red: 1, green: 2, blue: 3)
        let updated = base.with(parking)
        XCTAssertTrue(updated.parking.sameSetting(parking))
        XCTAssertTrue(updated.running.sameSetting(base.running))
    }

    func testColorConversion() {
        let state = LightingProtocol.State(zone: 0, mode: 0, red: 300, green: -5, blue: 128)
        XCTAssertEqual(state.red, 255)
        XCTAssertEqual(state.green, 0)
        XCTAssertEqual(state.mode, LightingProtocol.solid)
        XCTAssertEqual(state.rgb & 0xFFFFFF, 0xFF0080)
    }
}
