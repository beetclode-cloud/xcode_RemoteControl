import SwiftUI

/// Editar qué apps aparecen en el control: quitar, volver a poner, ordenar y
/// agregar apps nuevas por su código de la tienda de Samsung.
struct AppsEditorView: View {
    @ObservedObject var vm: RemoteViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var code = ""
    @State private var adding = false
    @State private var message: String?
    @State private var messageIsError = false

    private var hidden: [TVApp] { vm.allApps.filter { vm.hiddenAppIDs.contains($0.id) } }

    var body: some View {
        NavigationView {
            List {
                Section {
                    ForEach(vm.apps) { app in
                        row(app) {
                            Button {
                                withAnimation { vm.hideApp(app.id) }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Quitar \(app.name)")
                        }
                    }
                    .onMove { vm.moveApps(from: $0, to: $1) }
                } header: {
                    Text("En el control")
                } footer: {
                    Text("Arrastra ≡ para cambiar el orden. Quitar una app no la desinstala del TV.")
                }

                if !hidden.isEmpty {
                    Section("Quitadas") {
                        ForEach(hidden) { app in
                            row(app) {
                                Button {
                                    withAnimation { vm.showApp(app.id) }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.green)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Poner \(app.name)")
                            }
                            .swipeActions {
                                if vm.isCustom(app.id) {
                                    Button("Borrar", role: .destructive) { vm.removeCustomApp(app.id) }
                                }
                            }
                        }
                    }
                }

                Section {
                    HStack {
                        TextField("Código de la app, p. ej. 3202502038731", text: $code)
                            .keyboardType(.numberPad)
                            .disabled(adding)
                        if adding {
                            ProgressView()
                        } else {
                            Button("Agregar") { Task { await add() } }
                                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(messageIsError ? .red : .green)
                    }
                } header: {
                    Text("Agregar otra app")
                } footer: {
                    Text("Si una app instalada no aparece, busca su página en samsung.com (Apps para Smart TV): el código es el número que va tras «appId=» en la dirección. El nombre y el icono se traen solos.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Apps del control")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row<Accessory: View>(_ app: TVApp, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 12) {
            accessory()
            AppIcon(app: app)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(app.name)
            Spacer()
            if vm.runningAppIDs.contains(app.id) {
                Text("Abierta")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }

    private func add() async {
        adding = true
        message = nil
        defer { adding = false }
        do {
            let app = try await vm.addApp(code: code)
            code = ""
            messageIsError = false
            message = "Agregada: \(app.name)"
        } catch {
            messageIsError = true
            message = error.localizedDescription
        }
    }
}
