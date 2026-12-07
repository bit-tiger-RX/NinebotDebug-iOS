import Foundation

/// DIS v601 独立 P 档灯 / 行车灯设置（对应上游 `LightingProtocol`，索引 0xF1）。
public enum LightingProtocol {
    public static let parking = 0
    public static let running = 1

    public static let solid = 0
    public static let strobe = 1
    public static let breathing = 2

    static let boardID: UInt8 = 0x01
    static let btID: UInt8 = 0x3E
    static let command: UInt8 = 0x70
    static let ackCommand: UInt8 = 0x71
    static let index: UInt8 = 0xF1
    static let marker: UInt8 = 0xA5
    static let version: UInt8 = 2

    public struct State: Equatable {
        public let zone: Int
        public let mode: Int
        public let red: Int
        public let green: Int
        public let blue: Int

        public init(zone: Int, mode: Int, red: Int, green: Int, blue: Int) {
            self.zone = zone == LightingProtocol.running ? LightingProtocol.running : LightingProtocol.parking
            self.mode = min(max(mode, LightingProtocol.solid), LightingProtocol.breathing)
            self.red = min(max(red, 0), 255)
            self.green = min(max(green, 0), 255)
            self.blue = min(max(blue, 0), 255)
        }

        public var rgb: UInt32 {
            0xFF00_0000 | UInt32(red << 16) | UInt32(green << 8) | UInt32(blue)
        }

        public func sameSetting(_ other: State?) -> Bool {
            guard let other else { return false }
            return zone == other.zone && mode == other.mode
                && red == other.red && green == other.green && blue == other.blue
        }
    }

    public struct Settings: Equatable {
        public let parking: State
        public let running: State

        public init(parking: State, running: State) {
            self.parking = parking
            self.running = running
        }

        public func state(_ zone: Int) -> State {
            zone == LightingProtocol.running ? running : parking
        }

        public func with(_ replacement: State) -> Settings {
            replacement.zone == LightingProtocol.parking
                ? Settings(parking: replacement, running: running)
                : Settings(parking: parking, running: replacement)
        }

        public func sameSetting(_ other: Settings?) -> Bool {
            guard let other else { return false }
            return parking.sameSetting(other.parking) && running.sameSetting(other.running)
        }
    }

    public static func defaultState(_ zone: Int) -> State {
        zone == parking
            ? State(zone: parking, mode: breathing, red: 255, green: 105, blue: 180)
            : State(zone: running, mode: solid, red: 135, green: 206, blue: 250)
    }

    public static func defaults() -> Settings {
        Settings(parking: defaultState(parking), running: defaultState(running))
    }

    public static func setRequest(_ settings: Settings) -> [UInt8] {
        frame([
            version,
            UInt8(settings.parking.mode),
            UInt8(settings.parking.red), UInt8(settings.parking.green), UInt8(settings.parking.blue),
            UInt8(settings.running.mode),
            UInt8(settings.running.red), UInt8(settings.running.green), UInt8(settings.running.blue),
            marker
        ])
    }

    public static func readRequest() -> [UInt8] { frame([]) }

    public static func resetRequest() -> [UInt8] { frame([UInt8](repeating: 0, count: 10)) }

    public static func isReply(_ value: [UInt8]?) -> Bool {
        guard let value, value.count == 17 else { return false }
        return value[0] == 0x5A && value[1] == 0xA5
            && value[2] == 10
            && value[3] == boardID && value[4] == btID
            && value[5] == ackCommand && value[6] == index
            && value[7] == version
            && value[8] <= breathing && value[12] <= breathing
            && value[16] == marker
    }

    public static func readSettings(_ value: [UInt8]) throws -> Settings {
        guard isReply(value) else {
            throw FrameError.invalidLightingReply
        }
        return Settings(
            parking: State(zone: parking, mode: Int(value[8]),
                           red: Int(value[9]), green: Int(value[10]), blue: Int(value[11])),
            running: State(zone: running, mode: Int(value[12]),
                           red: Int(value[13]), green: Int(value[14]), blue: Int(value[15]))
        )
    }

    public static func zoneName(_ zone: Int) -> String {
        zone == running ? "行车灯" : "P 档灯"
    }

    public static func modeName(_ mode: Int) -> String {
        switch mode {
        case solid: return "单色"
        case strobe: return "爆闪"
        default: return "呼吸"
        }
    }

    public enum FrameError: Error, LocalizedError {
        case invalidLightingReply

        public var errorDescription: String? {
            switch self {
            case .invalidLightingReply: return "灯效应答格式或版本无效"
            }
        }
    }

    private static func frame(_ payload: [UInt8]) -> [UInt8] {
        var result: [UInt8] = [0x5A, 0xA5, UInt8(payload.count), btID, boardID, command, index]
        result.append(contentsOf: payload)
        return result
    }
}
