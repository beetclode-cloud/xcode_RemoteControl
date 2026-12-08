import Foundation

/// Cliente del control remoto local de los televisores Samsung (Tizen 2016+).
///
/// Se conecta por WebSocket seguro directamente al TV en la red local
/// (`wss://<ip>:8002/api/v2/channels/samsung.remote.control`), lo que hace que
/// cada pulsación sea casi instantánea: no pasa por la nube de Samsung.
///
/// La primera vez, el televisor muestra un aviso para permitir el control y
/// devuelve un *token* que guardamos para no volver a pedir permiso.
@MainActor
final class SamsungTVClient: NSObject, ObservableObject {

    enum Status: Equatable {
        case disconnected
        case connecting
        case waitingForAuthorization   // El TV muestra el diálogo "Permitir"
        case connected
        case failed(String)
    }

    @Published private(set) var status: Status = .disconnected
    /// Apps instaladas que entrega el TV (con icono cuando llega).
    @Published private(set) var apps: [TVApp] = []
    private var iconQueue: [String] = []     // ids de apps esperando icono
    private var iconInFlight: String?

    private var task: URLSessionWebSocketTask?
    private var urlSession: URLSession!
    private var pingTimer: Timer?
    private var usingToken = false
    private var host: String = ""
    private var retries = 0
    private var userDisconnected = false
    /// Esta sesión llegó a estar conectada: solo entonces reintentamos solos.
    private var sessionWasConnected = false
    private let maxRetries = 3
    private let appName: String
    private let tokenKey = "samsung_tv_token"

    private var token: String? {
        get { UserDefaults.standard.string(forKey: tokenKey) }
        set { UserDefaults.standard.set(newValue, forKey: tokenKey) }
    }

    var hasToken: Bool { !(token ?? "").isEmpty }

    init(appName: String = "Control TV") {
        self.appName = appName
        super.init()
        let config = URLSessionConfiguration.default
        // Generoso: durante el primer emparejamiento hay que esperar a que el
        // usuario acepte el aviso en la pantalla del TV.
        config.timeoutIntervalForRequest = 90
        config.waitsForConnectivity = false
        self.urlSession = URLSession(configuration: config,
                                     delegate: self,
                                     delegateQueue: nil)
    }

    var isConnected: Bool { status == .connected }

    // MARK: - Conexión

    /// Marca que estamos preparando la conexión (p. ej. esperando a que el TV
    /// termine de encender), para que nadie abra otra mientras tanto.
    func beginConnecting() {
        guard status != .connected else { return }
        userDisconnected = false
        status = .connecting
    }

    /// Termina sin conectar, con un mensaje para el usuario.
    func fail(_ message: String) {
        teardown()
        status = .failed(message)
    }

    func connect(host rawHost: String, isRetry: Bool = false) {
        let host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            status = .failed("Configura la IP del televisor en Ajustes.")
            return
        }
        self.host = host
        userDisconnected = false
        if !isRetry {
            sessionWasConnected = false
            retries = 0
        }
        teardown()
        status = .connecting

        let nameB64 = Data(appName.utf8).base64EncodedString()
        var urlString = "wss://\(host):8002/api/v2/channels/samsung.remote.control?name=\(nameB64)"
        if let token, !token.isEmpty {
            urlString += "&token=\(token)"
            usingToken = true
        } else {
            usingToken = false
        }
        guard let url = URL(string: urlString) else {
            status = .failed("Dirección inválida.")
            return
        }
        log("→ conectando \(usingToken ? "CON token" : "SIN token (pedirá permiso)")")

        let newTask = urlSession.webSocketTask(with: url)
        task = newTask
        newTask.resume()
        listen(on: newTask)
    }

    func disconnect() {
        userDisconnected = true
        teardown()
        status = .disconnected
    }

    /// Al volver a primer plano: si creemos estar conectados, lo comprobamos con
    /// un ping (iOS suele cortar el socket en segundo plano sin avisar). Si el
    /// ping falla, reconectamos usando el token, sin pedir permiso de nuevo.
    func verifyConnection() {
        guard status == .connected, let t = task else { return }
        t.sendPing { [weak self] error in
            Task { @MainActor in
                guard let self, t === self.task else { return }
                if error != nil {
                    self.log("ping falló al volver: reconectando")
                    self.connect(host: self.host)
                }
            }
        }
    }

    private func teardown() {
        pingTimer?.invalidate()
        pingTimer = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    /// Mantiene viva la conexión enviando un ping periódico.
    private func startKeepAlive() {
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.task?.sendPing { _ in } }
        }
    }

    // MARK: - Envío de teclas

    func send(_ key: RemoteKey) {
        guard status == .connected, let task else { return }
        let payload: [String: Any] = [
            "method": "ms.remote.control",
            "params": [
                "Cmd": "Click",
                "DataOfCmd": key.rawValue,
                "Option": "false",
                "TypeOfRemote": "SendRemoteKey"
            ]
        ]
        guard
            let data = try? JSONSerialization.data(withJSONObject: payload),
            let string = String(data: data, encoding: .utf8)
        else { return }

        task.send(.string(string)) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in
                guard let self, task === self.task else { return }
                self.handleFailure()
            }
        }
    }

    // MARK: - Apps del televisor

    /// Abre una app por el WebSocket. Devuelve `false` si no hay conexión.
    @discardableResult
    func launch(_ app: TVApp) -> Bool {
        guard status == .connected else { return false }
        emit("ed.apps.launch", data: [
            "appId": app.id,
            "action_type": app.appType == 2 ? "DEEP_LINK" : "NATIVE_LAUNCH"
        ])
        return true
    }

    /// Pide los iconos de uno en uno (el TV responde sin decir de qué app es).
    private func requestNextIcon() {
        guard iconInFlight == nil, !iconQueue.isEmpty else { return }
        let id = iconQueue.removeFirst()
        guard let path = apps.first(where: { $0.id == id })?.iconPath else {
            requestNextIcon(); return
        }
        iconInFlight = id
        emit("ed.apps.icon", data: ["iconPath": path])
    }

    private func emit(_ event: String, data: Any = "") {
        guard let task else { return }
        let payload: [String: Any] = [
            "method": "ms.channel.emit",
            "params": ["event": event, "to": "host", "data": data]
        ]
        guard
            let json = try? JSONSerialization.data(withJSONObject: payload),
            let string = String(data: json, encoding: .utf8)
        else { return }
        task.send(.string(string)) { _ in }
    }

    // MARK: - Recepción

    /// Escucha mensajes de *esta* tarea. Los avisos de tareas viejas (ya
    /// canceladas) se ignoran: antes podían cerrar la conexión nueva justo
    /// cuando el TV enviaba el token, y el permiso se perdía.
    private func listen(on t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self, t === self.task else { return }
                switch result {
                case .failure(let error):
                    self.log("recepción falló: \(error.localizedDescription)")
                    self.handleFailure()
                case .success(let message):
                    self.handle(message)
                    if t === self.task { self.listen(on: t) }
                }
            }
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        guard
            case let .string(text) = message,
            let data = text.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }

        let event = json["event"] as? String ?? ""
        log("← \(event)")

        switch event {
        case "ms.channel.connect":
            let payload = json["data"] as? [String: Any]
            if let raw = payload?["token"] {
                let newToken = "\(raw)"
                if !newToken.isEmpty, newToken != token {
                    token = newToken
                    log("token guardado")
                }
            }
            // Si entramos sin token y ahora ya lo tenemos, reconectamos con él:
            // solo esa sesión queda autorizada para enviar teclas.
            if !usingToken, hasToken {
                reconnectWithToken()
                return
            }
            retries = 0
            sessionWasConnected = true
            status = .connected
            startKeepAlive()
            if apps.isEmpty {
                // Los TV de 2021+ ya no responden a installedApp; la lista de la
                // barra de inicio (eden) sí suele llegar. Pedimos las dos.
                emit("ed.installedApp.get")
                emit("ed.edenApp.get")
            }

        case "ed.installedApp.get", "ed.edenApp.get":
            let received = parseApps(json["data"])
            log("\(event): \(received.count) apps")
            guard !received.isEmpty else { break }
            for app in received where !apps.contains(where: { $0.id == app.id }) {
                apps.append(app)
                if !(app.iconPath ?? "").isEmpty { iconQueue.append(app.id) }
            }
            requestNextIcon()

        case "ed.apps.icon":
            if let id = iconInFlight,
               let b64 = (json["data"] as? [String: Any])?["imageData"] as? String,
               let data = Data(base64Encoded: b64),
               let i = apps.firstIndex(where: { $0.id == id }) {
                apps[i].iconData = data
            }
            iconInFlight = nil
            requestNextIcon()

        case "ms.channel.unauthorized":
            // El TV rechazó el token (p. ej. se borró el dispositivo en el TV).
            token = nil
            teardown()
            status = .failed("El televisor rechazó el permiso. Pulsa Conectar y acepta el aviso en el TV.")

        case "ms.channel.timeOut":
            teardown()
            status = .failed("No se aceptó el aviso a tiempo. Pulsa Conectar y acéptalo en el TV.")

        default:
            log("evento no manejado: \(String(text.prefix(300)))")
        }
    }

    /// Lee una lista de apps venga en `data` o en `data.data`, con los nombres
    /// de campo que usan las distintas versiones de Tizen.
    private func parseApps(_ raw: Any?) -> [TVApp] {
        var list = raw as? [[String: Any]]
        if list == nil, let dict = raw as? [String: Any] {
            list = (dict["data"] as? [[String: Any]]) ?? (dict["apps"] as? [[String: Any]])
        }
        return (list ?? []).compactMap { item in
            guard let id = (item["appId"] ?? item["id"]).map({ "\($0)" }), !id.isEmpty else { return nil }
            let type = (item["app_type"] as? Int) ?? Int("\(item["app_type"] ?? "2")") ?? 2
            return TVApp(id: id,
                         name: (item["name"] ?? item["title"]).map { "\($0)" } ?? id,
                         appType: type,
                         iconPath: (item["icon"] ?? item["iconPath"]) as? String)
        }
    }

    /// Reabre la conexión usando el token recién obtenido, tras una breve pausa
    /// para que el televisor cierre la sesión de emparejamiento.
    private func reconnectWithToken() {
        let currentHost = host
        teardown()
        status = .connecting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, !self.userDisconnected else { return }
            self.connect(host: currentHost)
        }
    }

    /// Se perdió la conexión. Solo reintentamos solos si la sesión ya estaba
    /// conectada (con token) y se cortó. Si nunca llegó a conectar, o el TV
    /// estaba mostrando el aviso, NO reintentamos: cada intento nuevo deja
    /// otro aviso «Permitir» en la pantalla del TV.
    private func handleFailure() {
        let wasWaiting = (status == .waitingForAuthorization)
        teardown()
        guard !userDisconnected else { status = .disconnected; return }

        if hasToken, sessionWasConnected, !wasWaiting, retries < maxRetries {
            retries += 1
            status = .connecting
            let delay = Double(retries)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.userDisconnected, self.task == nil else { return }
                let host = self.host
                Task { @MainActor in
                    // Si el TV se apagó, no insistas: en espera podría mostrar avisos.
                    guard await TVRest.isAwake(host: host) else {
                        if self.task == nil, self.status == .connecting { self.status = .disconnected }
                        return
                    }
                    guard !self.userDisconnected, self.task == nil else { return }
                    self.connect(host: host, isRetry: true)
                }
            }
            return
        }

        status = .failed(wasWaiting
            ? "Se cortó la conexión mientras esperaba el permiso. Mantén la app abierta, pulsa Conectar y acepta el aviso en el TV."
            : "No se pudo conectar. Revisa que el TV esté encendido y en la misma red.")
    }

    private func log(_ text: String) {
        #if DEBUG
        print("[TV] \(text)")
        #endif
    }
}

// MARK: - Confianza en el certificado autofirmado del TV

extension SamsungTVClient: URLSessionDelegate, URLSessionWebSocketDelegate {

    nonisolated func urlSession(_ session: URLSession,
                                didReceive challenge: URLAuthenticationChallenge,
                                completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        // El puerto 8002 usa TLS con un certificado autofirmado del propio TV.
        if let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    nonisolated func urlSession(_ session: URLSession,
                                webSocketTask: URLSessionWebSocketTask,
                                didOpenWithProtocol proto: String?) {
        Task { @MainActor in
            guard webSocketTask === self.task, self.status != .connected else { return }
            // Abierta pero sin confirmar: sin token, el TV muestra "Permitir".
            guard self.usingToken else {
                self.status = .waitingForAuthorization
                return
            }
            // Con token el TV confirma al instante. Si tarda, es que está
            // mostrando el aviso igualmente: no abras otra conexión encima.
            self.status = .connecting
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, webSocketTask === self.task, self.status == .connecting else { return }
                self.log("con token pero sin respuesta: el TV está pidiendo permiso")
                self.status = .waitingForAuthorization
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession,
                                webSocketTask: URLSessionWebSocketTask,
                                didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
                                reason: Data?) {
        Task { @MainActor in
            guard webSocketTask === self.task else { return }   // tarea vieja
            self.log("el TV cerró la conexión (\(closeCode.rawValue))")
            self.handleFailure()
        }
    }
}
