import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var router = RouterService()
    @StateObject private var nodeManager = NodeManager()
    
    @State private var selectedTab = 0
    @State private var selectedBandCmd = "AT!BAND=00"
    @State private var ttlEnabled = false
    
    // حقول إضافة سيرفر جديد
    @State private var name = ""
    @State private var proto: NodeProtocol = .vlessWS
    @State private var address = ""
    @State private var portText = "443"
    @State private var secret = ""
    @State private var path = "/ws"
    @State private var sni = ""
    @State private var tlsEnabled = true
    @State private var copiedToast = false
    
    let bands = [
        ("تلقائي (Auto All)", "AT!BAND=00"),
        ("دمج B1 + B3", "AT!BAND=0B"),
        ("باند 3 (1800MHz)", "AT!BAND=03"),
        ("باند 41 (2500MHz)", "AT!BAND=0A")
    ]
    
    var body: some View {
        TabView(selection: $selectedTab) {
            routerTab
                .tabItem {
                    Label("الراوتر", systemImage: "antenna.radiowaves.left.and.right")
                }
                .tag(0)
            
            nodesTab
                .tabItem {
                    Label("السيرفرات", systemImage: "server.rack")
                }
                .tag(1)
        }
    }
    
    private var routerTab: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Circle()
                                .fill(router.isConnected ? Color.green : Color.red)
                                .frame(width: 10, height: 10)
                            Text(router.isConnected ? "متصل بـ Netgear MR1100" : "غير متصل")
                                .font(.headline)
                            Spacer()
                            Button("تحديث") {
                                Task { await router.fetchRouterStats() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        
                        TextField("IP الراوتر", text: $router.routerIP)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.decimalPad)
                        
                        Text(router.statusLog)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(title: "RSRP", value: router.rsrp, color: .blue)
                        StatCard(title: "SINR", value: router.sinr, color: .green)
                        StatCard(title: "RSRQ", value: router.rsrq, color: .orange)
                        StatCard(title: "الباند / الحرارة", value: "\(router.band) | \(router.temp)", color: .purple)
                    }
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Text("تحديد الباندات (AT Commands)")
                            .font(.headline)
                        
                        Picker("الباند", selection: $selectedBandCmd) {
                            ForEach(bands, id: \.1) { band in
                                Text(band.0).tag(band.1)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Button(action: {
                            router.sendATCommand(selectedBandCmd)
                        }) {
                            Text("تطبيق الباند الآن")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                    
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("تفعيل TTL 65 على الراوتر", isOn: $ttlEnabled)
                            .onChange(of: ttlEnabled) { newValue in
                                let cmd = newValue ? "AT+CGDCONT=1,\"IP\",\"internet\"" : "AT"
                                router.sendATCommand(cmd)
                            }
                        Text("يرسل أمر التهيئة مباشرة عبر منفذ 5510 في MR1100.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                }
                .padding()
            }
            .navigationTitle("NetgearX Control")
            .task {
                await router.fetchRouterStats()
            }
        }
    }
    
    private var nodesTab: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // نموذج إضافة سيرفر جديد
                    VStack(alignment: .leading, spacing: 10) {
                        Text("إضافة سيرفر جديد")
                            .font(.headline)
                        
                        Picker("البروتوكول", selection: $proto) {
                            ForEach(NodeProtocol.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: proto) { newProto in
                            if newProto == .trojanWSTLS {
                                tlsEnabled = true
                            }
                        }
                        
                        TextField("اسم السيرفر (مثال: VLESS SG)", text: $name)
                            .textFieldStyle(.roundedBorder)
                        
                        HStack {
                            TextField("العنوان / Host (مثال: sub.domain.com)", text: $address)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none)
                            TextField("المنفذ", text: $portText)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.numberPad)
                                .frame(width: 85)
                        }
                        
                        SecureField(proto == .vlessWS ? "UUID" : "Password", text: $secret)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                        
                        HStack {
                            TextField("WS Path (مثال: /ws)", text: $path)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none)
                            TextField("SNI (اختياري)", text: $sni)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none)
                        }
                        
                        Toggle("تفعيل TLS", isOn: $tlsEnabled)
                            .disabled(proto == .trojanWSTLS)
                        
                        Button(action: addNewServer) {
                            Text("حفظ وتوليد config.json")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                    
                    // قائمة السيرفرات المحفوظة
                    VStack(alignment: .leading, spacing: 10) {
                        Text("السيرفرات المحفوظة (\(nodeManager.nodes.count))")
                            .font(.headline)
                        
                        ForEach(nodeManager.nodes) { node in
                            let isSelected = node.id == nodeManager.activeNode?.id
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(node.name)
                                        .font(.subheadline.bold())
                                    Text("\(node.proto.rawValue) • \(node.address):\(node.port)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button(isSelected ? "نشط" : "تفعيل") {
                                    nodeManager.selectNode(node)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(isSelected ? .green : .blue)
                            }
                            .padding(10)
                            .background(Color(.tertiarySystemBackground))
                            .cornerRadius(10)
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                    
                    // معاينة ونسخ config.json
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("ملف config.json المولّد")
                                .font(.headline)
                            Spacer()
                            Button(copiedToast ? "تم النسخ" : "نسخ JSON") {
                                UIPasteboard.general.string = nodeManager.generatedJSON
                                copiedToast = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    copiedToast = false
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(nodeManager.generatedJSON)
                                .font(.system(.caption, design: .monospaced))
                                .padding(10)
                        }
                        .frame(maxHeight: 220)
                        .background(Color.black.opacity(0.6))
                        .cornerRadius(10)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(14)
                }
                .padding()
            }
            .navigationTitle("إدارة السيرفرات")
        }
    }
    
    private func addNewServer() {
        let trimmedAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAddr.isEmpty, !trimmedSecret.isEmpty else { return }
        
        let port = Int(portText) ?? 443
        nodeManager.addNode(
            name: name,
            proto: proto,
            address: trimmedAddr,
            port: port,
            uuidOrPassword: trimmedSecret,
            path: path,
            sni: sni,
            tlsEnabled: tlsEnabled
        )
        
        name = ""
        address = ""
        secret = ""
        sni = ""
        selectedTab = 1
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.title3.bold())
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }
}