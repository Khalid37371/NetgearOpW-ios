import Foundation
import Network

@MainActor
class RouterService: ObservableObject {
    @Published var routerIP: String = "192.168.1.1"
    @Published var password: String = "admin"
    @Published var isConnected: Bool = false
    @Published var statusLog: String = "جاهز للاتصال براوتر MR1100..."
    
    // قراءات الإشارة
    @Published var rsrp: String = "-- dBm"
    @Published var rsrq: String = "-- dB"
    @Published var sinr: String = "-- dB"
    @Published var band: String = "غير محدد"
    @Published var temp: String = "-- °C"
    
    // جلب بيانات الراوتر عبر HTTP JSON
    func fetchRouterStats() async {
        guard let url = URL(string: "http://\(routerIP)/api/model.json") else { return }
        statusLog = "جاري جلب البيانات من \(routerIP)..."
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let wwan = json["wwan"] as? [String: Any],
                   let signal = wwan["signalStrength"] as? [String: Any] {
                    self.rsrp = "\(signal["rsrp"] ?? "--") dBm"
                    self.rsrq = "\(signal["rsrq"] ?? "--") dB"
                    self.sinr = "\(signal["sinr"] ?? "--") dB"
                }
                if let wwanAdv = json["wwanadv"] as? [String: Any] {
                    self.band = "\(wwanAdv["curBand"] ?? "LTE")"
                }
                if let general = json["general"] as? [String: Any] {
                    self.temp = "\(general["devTemperature"] ?? "--") °C"
                }
                self.isConnected = true
                self.statusLog = "تم تحديث قراءات الإشارة بنجاح"
            }
        } catch {
            self.isConnected = false
            self.statusLog = "تعذر الاتصال بالراوتر: \(error.localizedDescription)"
        }
    }
    
    // إرسال أمر AT مباشر عبر منفذ Telnet 5510
    func sendATCommand(_ command: String) {
        statusLog = "جاري إرسال الأمر: \(command)..."
        let host = NWEndpoint.Host(routerIP)
        let port = NWEndpoint.Port(integerLiteral: 5510)
        let connection = NWConnection(host: host, port: port, using: .tcp)
        
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .ready:
                    let fullCmd = "\(command)\r\n".data(using: .utf8)!
                    connection.send(content: fullCmd, completion: .contentProcessed { err in
                        Task { @MainActor in
                            if let err = err {
                                self?.statusLog = "فشل الإرسال: \(err.localizedDescription)"
                            } else {
                                self?.statusLog = "تم تنفيذ \(command) بنجاح"
                            }
                            connection.cancel()
                        }
                    })
                case .failed(let error):
                    self?.statusLog = "خطأ في منفذ AT (5510): \(error.localizedDescription)"
                    connection.cancel()
                default:
                    break
                }
            }
        }
        connection.start(queue: .global())
    }
}