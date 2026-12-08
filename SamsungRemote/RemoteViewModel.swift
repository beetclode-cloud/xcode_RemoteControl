import Foundation
import Combine
import UIKit

/// Une el cliente del TV con los ajustes persistidos (IP y MAC) y expone
/// las acciones que usa la interfaz.
@MainActor
final class RemoteViewModel: ObservableObject {

    @Published var host: String {
        didSet { UserDefaults.standard.set(host, forKey: "tv_host") }
    }
    @Published var mac: String {
        didSet { UserDefaults.standard.set(mac, forKey: "tv_mac") }
    }

    let client = SamsungTVClient()
    private var bag = Set<AnyCancellable>()
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var lastStatus: SamsungTVClient.Status = .disconnected

    /// Apps comprobadas por REST, por si el TV no entrega su lista completa.
    @Published private(set) var fallbackApps: [TVApp] = []
    /// App que está en pantalla en el TV y apps abiertas en segundo plano.
    @Published private(set) var visibleAppID: String?
    @Published private(set) var runningAppIDs: Set<String> = []

    /// Iconos descargados de la tienda de Samsung, por id de app.
    @Published private(set) var iconCache: [String: Data] = [:]

    /// Apps que agregaste a mano por su código.
    @Published private(set) var customApps: [TVApp] = []
    /// Apps que quitaste del control (siguen instaladas en el TV).
    @Published private(set) var hiddenAppIDs: Set<String> = []
    /// Orden que elegiste (ids); las apps nuevas van al final.
    @Published private(set) var appOrder: [String] = []

    /// Todas las apps conocidas: las del TV (o del catálogo) más las tuyas,
    /// en tu orden, con los iconos de la tienda donde falten.
    var allApps: [TVApp] {
        var list = client.apps.isEmpty ? fallbackApps : client.apps
        for app in customApps where !list.contains(where: { $0.id == app.id }) { list.append(app) }
        let rank = Dictionary(uniqueKeysWithValues: appOrder.enumerated().map { ($1, $0) })
        list = list.enumerated()
            .sorted { (rank[$0.element.id] ?? 10_000 + $0.offset) < (rank[$1.element.id] ?? 10_000 + $1.offset) }
            .map(\.element)
        return list.map { app in
            var app = app
            if app.iconData == nil { app.iconData = iconCache[app.id] }
            return app
        }
    }

    /// Apps que se muestran en el control.
    var apps: [TVApp] { allApps.filter { !hiddenAppIDs.contains($0.id) } }

    private static let savedAppsKey = "tv_apps"
    private static let customAppsKey = "tv_custom_apps"
    private static let hiddenAppsKey = "tv_hidden_apps"
    private static let appOrderKey = "tv_app_order"
    private static var iconsDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AppIcons", isDirectory: true)
    }

    var status: SamsungTVClient.Status { client.status }

    init() {
        host = UserDefaults.standard.string(forKey: "tv_host") ?? ""
        mac = UserDefaults.standard.string(forKey: "tv_mac") ?? ""
        restoreSavedApps()
        hiddenAppIDs = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenAppsKey) ?? [])
        appOrder = UserDefaults.standard.stringArray(forKey: Self.appOrderKey) ?? []
        // Iconos que aún no estén en caché (no hace falta el TV para esto).
        Task { await self.loadIcons(for: self.allApps) }

        // Reenvía los cambios del cliente para refrescar la interfaz.
        client.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)

        // En cuanto el emparejamiento termina (bien o mal), libera el tiempo
        // extra que pedimos a iOS en segundo plano.
        client.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self else { return }
                switch status {
                case .connecting, .waitingForAuthorization: break
                default: self.endBackgroundTask()
                }
                if status == .connected, self.lastStatus != .connected {
                    Task { await self.didConnect() }
                }
                self.lastStatus = status
            }
            .store(in: &bag)
    }

    // MARK: - Al conectar

    private func didConnect() async {
        await fillMACIfNeeded()
        await loadFallbackApps()      // se vuelve a comprobar por si instalaste o borraste apps
        await refreshAppStates()
    }

    /// Lee la MAC del TV y la guarda, para poder encenderlo con Wake-on-LAN
    /// sin que tengas que escribirla.
    func fillMACIfNeeded() async {
        guard mac.isEmpty, !host.isEmpty,
              let found = await TVRest.deviceMAC(host: host) else { return }
        mac = found
    }

    // MARK: - Apps del televisor

    /// Comprueba qué apps del catálogo están instaladas (probando cada uno de
    /// sus IDs) y descarga sus iconos.
    private func loadFallbackApps() async {
        let host = self.host
        let found = await withTaskGroup(of: (Int, TVApp?).self) { group -> [TVApp] in
            for (i, entry) in TVRest.catalog.enumerated() {
                group.addTask {
                    for id in entry.ids where await TVRest.appState(host: host, id: id) != nil {
                        return (i, TVApp(id: id, name: entry.name,
                                         iconURL: entry.icon.flatMap(URL.init(string:))))
                    }
                    return (i, nil)
                }
            }
            var results: [(Int, TVApp)] = []
            for await (i, app) in group { if let app { results.append((i, app)) } }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
        guard !found.isEmpty else { return }   // TV inaccesible: conserva lo guardado
        fallbackApps = found
        saveApps(found)
        await loadIcons(for: allApps)
    }

    /// Descarga los iconos que falten y los guarda en caché en el teléfono.
    private func loadIcons(for apps: [TVApp]) async {
        let dir = Self.iconsDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let missing = apps.filter { $0.iconData == nil && iconCache[$0.id] == nil }
        let downloaded = await withTaskGroup(of: (String, Data?).self) { group -> [String: Data] in
            for app in missing {
                group.addTask {
                    // Primero el icono conocido; si no hay o cambió, el de su
                    // ficha en la web de Samsung.
                    var data = await Self.download(app.iconURL)
                    if data == nil, Self.isStoreID(app.id) {
                        data = await Self.download(await TVRest.storeInfo(id: app.id)?.icon)
                    }
                    guard let data else { return (app.id, nil) }
                    try? data.write(to: dir.appendingPathComponent("\(app.id).png"))
                    return (app.id, data)
                }
            }
            var out: [String: Data] = [:]
            for await (id, data) in group { if let data { out[id] = data } }
            return out
        }
        iconCache.merge(downloaded) { _, new in new }
    }

    nonisolated private static func download(_ url: URL?) async -> Data? {
        guard let url,
              let result = try? await URLSession.shared.data(from: url),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              UIImage(data: result.0) != nil
        else { return nil }
        return result.0
    }

    /// Los códigos de la tienda de Samsung son solo números.
    nonisolated private static func isStoreID(_ id: String) -> Bool {
        !id.isEmpty && id.allSatisfy(\.isNumber)
    }

    // MARK: - Editar la lista de apps

    func hideApp(_ id: String) {
        hiddenAppIDs.insert(id)
        UserDefaults.standard.set(Array(hiddenAppIDs), forKey: Self.hiddenAppsKey)
    }

    func showApp(_ id: String) {
        hiddenAppIDs.remove(id)
        UserDefaults.standard.set(Array(hiddenAppIDs), forKey: Self.hiddenAppsKey)
    }

    /// Reordena las apps visibles (desde la lista de edición).
    func moveApps(from source: IndexSet, to destination: Int) {
        var ids = apps.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        let rest = allApps.map(\.id).filter { !ids.contains($0) }
        appOrder = ids + rest
        UserDefaults.standard.set(appOrder, forKey: Self.appOrderKey)
    }

    enum AddAppError: LocalizedError {
        case invalid, notInstalled, notFound
        var errorDescription: String? {
            switch self {
            case .invalid: return "Escribe el código de la app (solo números)."
            case .notInstalled: return "Esa app no está instalada en el TV."
            case .notFound: return "No encontré una app con ese código."
            }
        }
    }

    /// Agrega una app por su código de la tienda de Samsung. Comprueba que esté
    /// instalada (si el TV está encendido) y trae su nombre e icono oficiales.
    func addApp(code raw: String) async throws -> TVApp {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !id.contains(" "), !id.contains("/") else { throw AddAppError.invalid }
        if let existing = allApps.first(where: { $0.id == id }) {
            showApp(id)
            return existing
        }
        let host = self.host
        let tvOn = !host.isEmpty ? await TVRest.isAwake(host: host) : false
        let state = tvOn ? await TVRest.appState(host: host, id: id) : nil
        if tvOn, state == nil { throw AddAppError.notInstalled }
        let info = Self.isStoreID(id) ? await TVRest.storeInfo(id: id) : nil
        guard let name = info?.name ?? state?.name else { throw AddAppError.notFound }
        let app = TVApp(id: id, name: name, iconURL: info?.icon)
        customApps.append(app)
        saveCustomApps()
        showApp(id)
        await loadIcons(for: [app])
        return app
    }

    /// Quita una app agregada a mano.
    func removeCustomApp(_ id: String) {
        customApps.removeAll { $0.id == id }
        saveCustomApps()
    }

    func isCustom(_ id: String) -> Bool { customApps.contains { $0.id == id } }

    private func saveCustomApps() {
        let rows = customApps.map { [$0.id, $0.name, $0.iconURL?.absoluteString ?? ""] }
        UserDefaults.standard.set(rows, forKey: Self.customAppsKey)
    }

    private func saveApps(_ apps: [TVApp]) {
        let rows = apps.map { [$0.id, $0.name, $0.iconURL?.absoluteString ?? ""] }
        UserDefaults.standard.set(rows, forKey: Self.savedAppsKey)
    }

    /// Muestra al instante las apps de la última vez, con sus iconos en caché.
    private func restoreSavedApps() {
        guard let rows = UserDefaults.standard.array(forKey: Self.savedAppsKey) as? [[String]] else { return }
        fallbackApps = rows.compactMap { row in
            guard row.count == 3 else { return nil }
            return TVApp(id: row[0], name: row[1], iconURL: URL(string: row[2]))
        }
        if let rows = UserDefaults.standard.array(forKey: Self.customAppsKey) as? [[String]] {
            customApps = rows.compactMap { row in
                guard row.count == 3 else { return nil }
                return TVApp(id: row[0], name: row[1], iconURL: URL(string: row[2]))
            }
        }
        for app in fallbackApps + customApps {
            if let data = try? Data(contentsOf: Self.iconsDir.appendingPathComponent("\(app.id).png")) {
                iconCache[app.id] = data
            }
        }
    }

    /// Consulta qué app está en pantalla y cuáles están abiertas.
    func refreshAppStates() async {
        guard !host.isEmpty else { return }
        let host = self.host
        let ids = allApps.map(\.id)
        let states = await withTaskGroup(of: (String, TVRest.AppState?).self) { group -> [String: TVRest.AppState] in
            for id in ids { group.addTask { (id, await TVRest.appState(host: host, id: id)) } }
            var out: [String: TVRest.AppState] = [:]
            for await (id, state) in group { if let state { out[id] = state } }
            return out
        }
        runningAppIDs = Set(states.filter { $0.value.running }.map(\.key))
        visibleAppID = states.first { $0.value.visible }?.key
    }

    /// Cierra una app del TV, aunque esté en segundo plano.
    func close(_ app: TVApp) {
        let host = self.host
        runningAppIDs.remove(app.id)
        if visibleAppID == app.id { visibleAppID = nil }
        Task {
            await TVRest.close(host: host, id: app.id)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await refreshAppStates()
        }
    }

    /// Cierra todas las apps abiertas.
    func closeAllApps() {
        for app in allApps where runningAppIDs.contains(app.id) { close(app) }
    }

    func launch(_ app: TVApp) {
        // Por REST (puerto 8001): el AU8000 ignora «ed.apps.launch» del WebSocket
        // pero sí abre las apps así (comprobado). El WebSocket queda de respaldo.
        let host = self.host
        Task {
            if await !TVRest.launch(host: host, id: app.id) {
                client.launch(app)
            }
        }
        visibleAppID = app.id
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            await refreshAppStates()
        }
    }

    // MARK: - Segundo plano

    /// La app pasa a segundo plano (p. ej. para aceptar el aviso del TV desde
    /// otra app). Si estamos emparejando, pide a iOS ~30 s más de ejecución
    /// para que la conexión siga viva y reciba el token cuando aceptes.
    func enteredBackground() {
        switch client.status {
        case .connecting, .waitingForAuthorization:
            guard backgroundTask == .invalid else { return }
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "EmparejarTV") { [weak self] in
                self?.endBackgroundTask()
            }
        default:
            break
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    /// Conecta solo si hace falta. Se llama al abrir la app y cada vez que
    /// vuelve a primer plano, para reconectar al instante tras desbloquear.
    func connectIfNeeded(waitForBoot: Bool = false) {
        guard !host.isEmpty else { return }
        // La MAC se puede leer sin emparejar: así el encendido funciona cuanto antes.
        if mac.isEmpty { Task { await fillMACIfNeeded() } }
        switch client.status {
        case .connected:
            // iOS puede haber cortado el socket en segundo plano: compruébalo.
            client.verifyConnection()
        case .connecting, .waitingForAuthorization:
            // No abras otra conexión: cada intento es otro aviso en el TV.
            return
        default:
            startConnection(waitForBoot: waitForBoot)
        }
    }

    func reconnect() {
        guard client.status != .connecting, client.status != .waitingForAuthorization else { return }
        startConnection(waitForBoot: false)
    }

    /// Abre UNA sola conexión, y solo cuando el TV está encendido del todo.
    /// Conectar mientras arranca o está en espera hacía que el TV acumulara
    /// varios avisos «Permitir» al encenderse.
    private func startConnection(waitForBoot: Bool) {
        let host = self.host
        client.beginConnecting()
        Task {
            let deadline = Date().addingTimeInterval(waitForBoot ? 30 : 0)
            var awake = await TVRest.isAwake(host: host)
            var wasBooting = false
            while !awake, Date() < deadline {
                wasBooting = true
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard client.status == .connecting else { return }   // cancelado
                awake = await TVRest.isAwake(host: host)
            }
            guard client.status == .connecting, host == self.host else { return }
            guard awake else {
                client.fail(waitForBoot
                    ? "El TV no respondió al encender. Pulsa encender otra vez."
                    : "El TV está apagado o no está en la red. Pulsa encender.")
                return
            }
            // Recién encendido, el control remoto tarda un poco más en estar listo.
            if wasBooting { try? await Task.sleep(nanoseconds: 2_500_000_000) }
            guard client.status == .connecting else { return }
            client.connect(host: host)
        }
    }

    func disconnect() {
        client.disconnect()
    }

    func press(_ key: RemoteKey) {
        // El háptico se dispara en PressableStyle al pulsar, no aquí.
        if key == .power {
            handlePower()
            return
        }
        if client.status != .connected {
            connectIfNeeded()
        }
        client.send(key)
    }

    /// El botón de encendido hace dos cosas según el estado:
    /// - Conectado: envía KEY_POWER para **apagar** el TV.
    /// - Desconectado: lo **despierta** con Wake-on-LAN y reconecta cuando arranque.
    private func handlePower() {
        if client.status == .connected {
            client.send(.power)
            // Se apaga: cierra la conexión nosotros para no reintentar contra
            // un TV en espera.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.client.disconnect()
            }
            return
        }
        if !mac.isEmpty {
            WakeOnLAN.wake(mac: mac, ip: host)
        }
        // Espera a que el TV termine de encender y conecta una sola vez.
        connectIfNeeded(waitForBoot: true)
    }
}
