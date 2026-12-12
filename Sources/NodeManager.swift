import Foundation

enum NodeProtocol: String, CaseIterable, Codable {
    case vlessWS = "VLESS WS"
    case trojanWSTLS = "Trojan WS TLS"
}

struct ServerNode: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var proto: NodeProtocol
    var address: String
    var port: Int
    var uuidOrPassword: String
    var path: String
    var sni: String
    var tlsEnabled: Bool
}

@MainActor
class NodeManager: ObservableObject {
    @Published var nodes: [ServerNode] = [] {
        didSet { saveNodes() }
    }
    @Published var activeNodeID: UUID? {
        didSet { saveActiveID() }
    }
    @Published var generatedJSON: String = "{}"
    
    private let nodesKey = "NetgearX_ServerNodes_v1"
    private let activeKey = "NetgearX_ActiveNodeID_v1"
    
    init() {
        loadNodes()
        if nodes.isEmpty {
            let sample = ServerNode(
                name: "VLESS Main",
                proto: .vlessWS,
                address: "example.com",
                port: 443,
                uuidOrPassword: "00000000-0000-0000-0000-000000000000",
                path: "/ws",
                sni: "example.com",
                tlsEnabled: true
            )
            nodes = [sample]
            activeNodeID = sample.id
        }
        rebuildConfigJSON()
    }
    
    var activeNode: ServerNode? {
        nodes.first(where: { $0.id == activeNodeID }) ?? nodes.first
    }
    
    func addNode(
        name: String,
        proto: NodeProtocol,
        address: String,
        port: Int,
        uuidOrPassword: String,
        path: String,
        sni: String,
        tlsEnabled: Bool
    ) {
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        let cleanSNI = sni.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? address : sni
        let node = ServerNode(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? proto.rawValue : name,
            proto: proto,
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            port: port,
            uuidOrPassword: uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines),
            path: cleanPath,
            sni: cleanSNI,
            tlsEnabled: proto == .trojanWSTLS ? true : tlsEnabled
        )
        nodes.append(node)
        activeNodeID = node.id
        rebuildConfigJSON()
    }
    
    func selectNode(_ node: ServerNode) {
        activeNodeID = node.id
        rebuildConfigJSON()
    }
    
    func deleteNode(at offsets: IndexSet) {
        let removedIDs = offsets.map { nodes[$0].id }
        nodes.remove(atOffsets: offsets)
        if let current = activeNodeID, removedIDs.contains(current) {
            activeNodeID = nodes.first?.id
        }
        rebuildConfigJSON()
    }
    
    func rebuildConfigJSON() {
        guard let node = activeNode else {
            generatedJSON = "{}"
            return
        }
        
        let outbound: [String: Any]
        if node.proto == .vlessWS {
            outbound = [
                "tag": "proxy",
                "protocol": "vless",
                "settings": [
                    "vnext": [
                        [
                            "address": node.address,
                            "port": node.port,
                            "users": [
                                [
                                    "id": node.uuidOrPassword,
                                    "encryption": "none",
                                    "flow": ""
                                ]
                            ]
                        ]
                    ]
                ],
                "streamSettings": buildStreamSettings(for: node)
            ]
        } else {
            outbound = [
                "tag": "proxy",
                "protocol": "trojan",
                "settings": [
                    "servers": [
                        [
                            "address": node.address,
                            "port": node.port,
                            "password": node.uuidOrPassword
                        ]
                    ]
                ],
                "streamSettings": buildStreamSettings(for: node)
            ]
        }
        
        let config: [String: Any] = [
            "log": [
                "loglevel": "warning"
            ],
            "inbounds": [
                [
                    "tag": "socks-in",
                    "port": 10808,
                    "listen": "127.0.0.1",
                    "protocol": "socks",
                    "settings": [
                        "udp": true
                    ]
                ],
                [
                    "tag": "http-in",
                    "port": 10809,
                    "listen": "127.0.0.1",
                    "protocol": "http"
                ]
            ],
            "outbounds": [
                outbound,
                [
                    "tag": "direct",
                    "protocol": "freedom"
                ]
            ],
            "routing": [
                "domainStrategy": "AsIs",
                "rules": [
                    [
                        "type": "field",
                        "ip": ["geoip:private"],
                        "outboundTag": "direct"
                    ]
                ]
            ]
        ]
        
        if let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]),
           let jsonStr = String(data: data, encoding: .utf8) {
            generatedJSON = jsonStr
        }
    }
    
    private func buildStreamSettings(for node: ServerNode) -> [String: Any] {
        var stream: [String: Any] = [
            "network": "ws",
            "wsSettings": [
                "path": node.path,
                "headers": [
                    "Host": node.address
                ]
            ]
        ]
        
        if node.tlsEnabled || node.proto == .trojanWSTLS {
            stream["security"] = "tls"
            stream["tlsSettings"] = [
                "serverName": node.sni,
                "allowInsecure": false
            ]
        } else {
            stream["security"] = "none"
        }
        return stream
    }
    
    private func saveNodes() {
        if let data = try? JSONEncoder().encode(nodes) {
            UserDefaults.standard.set(data, forKey: nodesKey)
        }
    }
    
    private func loadNodes() {
        if let data = UserDefaults.standard.data(forKey: nodesKey),
           let decoded = try? JSONDecoder().decode([ServerNode].self, from: data) {
            nodes = decoded
        }
        if let str = UserDefaults.standard.string(forKey: activeKey),
           let uuid = UUID(uuidString: str) {
            activeNodeID = uuid
        }
    }
    
    private func saveActiveID() {
        UserDefaults.standard.set(activeNodeID?.uuidString, forKey: activeKey)
    }
}