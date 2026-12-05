import Foundation
import CoreBluetooth
import NinebotDebugCore

/// Android's `BluetoothLeScanner` half of `VehicleHandshakeActivity`.
///
/// Same filtering rules: an unfiltered scan lists everything; a normal scan
/// keeps only plausible vehicles (known serial prefix or `0W…`) and drops the
/// `NBNavi*` navigation endpoint. Scanning stops after 8 seconds, like the
/// Android `finishScanRunnable`.
final class VehicleScanner: NSObject {
    struct Hit: Identifiable, Hashable {
        let id: UUID
        let name: String
        let rssi: Int
        /// 由 `retrieveConnectedPeripherals` 找回的系统已连接设备（不会出现在广播里）。
        var isConnected: Bool = false

        var modelLabel: String? { VehicleModelCatalog.scanLabel(name) }
        var isVehicleCandidate: Bool { VehicleModelCatalog.isVehicleCandidate(name) }
    }

    static let vehicleServices: [CBUUID] = [
        CBUUID(string: "6e400001-b5a3-f393-e0a9-e50e24dcca9e"),
        CBUUID(string: "6e400001-0000-0000-006e-696e65626f74")
    ]

    var onHits: (([Hit]) -> Void)?
    var onState: ((CBManagerState) -> Void)?
    var onFinished: ((Bool) -> Void)?   // unfiltered flag

    private var central: CBCentralManager!
    private let queue = DispatchQueue(label: "ninebot.debug.scanner")
    private var hits: [UUID: Hit] = [:]
    private var scanning = false
    private var unfiltered = false
    private var pendingUnfiltered: Bool?
    private var stopWork: DispatchWorkItem?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: queue)
    }

    func start(unfiltered: Bool) {
        queue.async {
            // 刚启动时 CoreBluetooth 状态可能还是 .unknown（例如首次授权），
            // 记下请求，等 poweredOn 后自动开始，避免「点扫描没反应」。
            guard self.central.state == .poweredOn else {
                self.pendingUnfiltered = unfiltered
                self.onState?(self.central.state)
                return
            }
            self.begin(unfiltered: unfiltered)
        }
    }

    private func begin(unfiltered: Bool) {
        guard !scanning else { return }
        pendingUnfiltered = nil
        scanning = true
        self.unfiltered = unfiltered
        hits.removeAll()
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        collectConnected()
        let work = DispatchWorkItem { self.finish() }
        stopWork?.cancel()
        stopWork = work
        queue.asyncAfter(deadline: .now() + 8, execute: work)
    }

    /// 车机与九号出行 App 保持连接后会停止广播，此时只能从系统已连接列表里找。
    private func collectConnected() {
        for peripheral in central.retrieveConnectedPeripherals(withServices: Self.vehicleServices) {
            let name = peripheral.name ?? ""
            guard !name.isEmpty else { continue }
            hits[peripheral.identifier] = Hit(
                id: peripheral.identifier,
                name: name,
                rssi: hits[peripheral.identifier]?.rssi ?? 0,
                isConnected: true
            )
        }
        publish()
    }

    func stop() {
        queue.async { self.finish() }
    }

    private func finish() {
        guard scanning else { return }
        scanning = false
        stopWork?.cancel()
        stopWork = nil
        central.stopScan()
        publish()
        onFinished?(unfiltered)
    }

    private func publish() {
        var values = Array(hits.values)
        if !unfiltered {
            values = values.filter { $0.isVehicleCandidate }
        }
        values.sort { $0.rssi > $1.rssi }
        let list = values
        DispatchQueue.main.async { self.onHits?(list) }
    }
}

extension VehicleScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        DispatchQueue.main.async { self.onState?(central.state) }
        if central.state == .poweredOn, let pending = pendingUnfiltered {
            begin(unfiltered: pending)
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertised = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = (advertised?.isEmpty == false ? advertised : peripheral.name) ?? ""
        guard !name.isEmpty else { return }
        hits[peripheral.identifier] = Hit(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        publish()
    }
}
