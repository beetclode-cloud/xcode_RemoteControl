import SwiftUI

struct SettingsView: View {
    @ObservedObject var vm: RemoteViewModel
    @StateObject private var discovery = TVDiscovery()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        discovery.start()
                    } label: {
                        HStack {
                            Label("Buscar televisores", systemImage: "wifi")
                            Spacer()
                            if discovery.isScanning { ProgressView() }
                        }
                    }
                    .disabled(discovery.isScanning)

                    ForEach(discovery.devices) { device in
                        Button {
                            vm.host = device.ip
                            vm.reconnect()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name).foregroundStyle(.primary)
                                    Text(device.ip)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if vm.host == device.ip {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Buscar en la red")
                } footer: {
                    if discovery.isScanning {
                        Text("Buscando televisores Samsung en tu Wi-Fi…")
                    } else if discovery.devices.isEmpty {
                        Text("El TV debe estar encendido y en la misma red Wi-Fi. Si no aparece, escribe la IP abajo a mano.")
                    } else {
                        Text("Toca tu televisor para usarlo.")
                    }
                }

                Section {
                    LabeledContent("IP del TV") {
                        TextField("192.168.1.50", text: $vm.host)
                            .keyboardType(.numbersAndPunctuation)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("MAC (opcional)") {
                        TextField("AA:BB:CC:DD:EE:FF", text: $vm.mac)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Televisor")
                } footer: {
                    Text("La IP la encuentras en el TV: Ajustes › General › Red › Estado de la red. La MAC solo se usa para encender el televisor cuando está apagado del todo.")
                }

                Section {
                    Button("Conectar") { vm.reconnect() }
                        .disabled(vm.host.isEmpty)
                    Button("Desconectar", role: .destructive) { vm.disconnect() }
                } footer: {
                    Text("La primera vez, el televisor mostrará un aviso para permitir el control. Acéptalo y la app guardará el permiso: no volverá a pedirlo.")
                }

                Section("Estado") {
                    HStack(spacing: 8) {
                        Circle().fill(vm.status.color).frame(width: 10, height: 10)
                        Text(vm.status.detailText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") {
                        vm.connectIfNeeded()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if vm.host.isEmpty { discovery.start() }
            }
        }
    }
}
