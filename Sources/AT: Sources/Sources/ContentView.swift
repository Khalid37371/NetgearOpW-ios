import SwiftUI

struct ContentView: View {
    @StateObject private var router = RouterService()
    @State private var selectedBandCmd = "AT!BAND=00"
    @State private var ttlEnabled = false
    
    let bands = [
        ("تلقائي (Auto All)", "AT!BAND=00"),
        ("دمج B1 + B3", "AT!BAND=0B"),
        ("باند 3 (1800MHz)", "AT!BAND=03"),
        ("باند 41 (2500MHz)", "AT!BAND=0A")
    ]
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // بطاقة حالة الاتصال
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
                    
                    // شبكة قراءات الإشارة
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(title: "RSRP", value: router.rsrp, color: .blue)
                        StatCard(title: "SINR", value: router.sinr, color: .green)
                        StatCard(title: "RSRQ", value: router.rsrq, color: .orange)
                        StatCard(title: "الباند / الحرارة", value: "\(router.band) | \(router.temp)", color: .purple)
                    }
                    
                    // التحكم بالباندات وأوامر AT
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
                    
                    // إعداد TTL 65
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