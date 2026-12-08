import SwiftUI

struct ContentView: View {
    @StateObject private var vm = RemoteViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var showAppsEditor = false
    @State private var isPlaying = true      // estado local del botón reproducir/pausar
    @State private var showMedia = true      // tarjetas VOL/reproducción visibles (si no, apps)
    @State private var usesTrackpad = false  // tarjeta grande: D-pad o trackpad
    @State private var showKeypad = false    // tarjeta grande: teclado numérico
    @State private var blink = false         // flecha intermitente cuando están ocultas

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 16) {
                topBar
                Divider().overlay(Color.white.opacity(0.08))

                if vm.status != .connected {
                    statusPill
                    if vm.mac.isEmpty { macHintPill }
                }

                if showMedia {
                    HStack(spacing: 14) {
                        volumeCard
                        mediaCard
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                } else {
                    appsPanel
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                collapseHandle

                // Ocupa todo el alto que quede, así nada se sale de la pantalla
                // ni se mete bajo la barra de estado en iPhones más bajos.
                bigCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { SettingsView(vm: vm) }
        .sheet(isPresented: $showAppsEditor) { AppsEditorView(vm: vm) }
        .onAppear {
            if vm.host.isEmpty { showSettings = true } else { vm.connectIfNeeded() }
        }
        .onChange(of: scenePhase) { phase in
            // Reconecta al instante al volver a primer plano (p. ej. tras desbloquear).
            if phase == .active { vm.connectIfNeeded() }
            if phase == .background { vm.enteredBackground() }
        }
    }

    // MARK: - Barra superior

    private var topBar: some View {
        HStack {
            Button { vm.press(.power) } label: {
                Image(systemName: "power")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.red)
            }
            .buttonStyle(PressableStyle())

            Spacer()

            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Color.faint)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 2)
    }

    private var statusPill: some View {
        HStack(spacing: 8) {
            Circle().fill(vm.status.color).frame(width: 8, height: 8)
            Text(vm.status.detailText)
                .font(.footnote)
                .foregroundStyle(Color(white: 0.72))
                .lineLimit(2)
            Spacer(minLength: 0)
            if case .failed = vm.status {
                Button("Reintentar") { vm.reconnect() }
                    .font(.footnote.weight(.semibold))
                    .disabled(vm.host.isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.cardBG)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Aviso cuando el TV está desconectado y no hay MAC: sin ella el botón de
    /// encendido no puede despertar el televisor apagado.
    private var macHintPill: some View {
        Button { showSettings = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.footnote)
                    .foregroundStyle(.yellow)
                Text("Para encender el TV apagado, agrega su MAC en Ajustes.")
                    .font(.footnote)
                    .foregroundStyle(Color(white: 0.72))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.cardBG)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tarjeta de volumen

    private var volumeCard: some View {
        ControlCard {
            VStack(spacing: 14) {
                HStack {
                    Text("VOL")
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(Color.faint)
                    Spacer()
                    CircleKey(systemImage: "plus", size: 60) { vm.press(.volumeUp) }
                }
                HStack {
                    CircleKey(systemImage: "speaker.slash.fill",
                              glyphColor: Color.faint, size: 50, glyphScale: 0.38,
                              recessed: true) { vm.press(.mute) }
                    Spacer()
                    CircleKey(systemImage: "minus", size: 60) { vm.press(.volumeDown) }
                }
            }
            .frame(height: 134)
        }
    }

    // MARK: - Tarjeta de reproducción

    private var mediaCard: some View {
        ControlCard {
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    CircleKey(systemImage: "playpause.fill", size: 60) {
                        vm.press(isPlaying ? .pause : .play)
                        isPlaying.toggle()
                    }
                    Spacer()
                }
                HStack {
                    CircleKey(systemImage: "backward.fill", size: 54, glyphScale: 0.34) { vm.press(.rewind) }
                    Spacer()
                    CircleKey(systemImage: "forward.fill", size: 54, glyphScale: 0.34) { vm.press(.forward) }
                }
            }
            .frame(height: 134)
        }
    }

    // MARK: - Tarjeta grande (D-pad + teclado, deslizable)

    // MARK: - Asa para ocultar/mostrar volumen y reproducción

    private var collapseHandle: some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { showMedia.toggle() }
        } label: {
            VStack(spacing: 1) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 38, height: 5)
                Image(systemName: showMedia ? "chevron.compact.up" : "chevron.compact.down")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(showMedia ? Color.faint : Color.white)
                    // Intermitente mientras los controles están ocultos.
                    .opacity(showMedia ? 0.6 : (blink ? 1 : 0.2))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { v in
                if v.translation.height < -15, showMedia {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { showMedia = false }
                } else if v.translation.height > 15, !showMedia {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { showMedia = true }
                }
            }
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { blink = true }
        }
        .accessibilityLabel(showMedia ? "Ocultar volumen y reproducción" : "Mostrar volumen y reproducción")
    }

    // MARK: - Apps del televisor (cuando los controles están ocultos)

    private var appsPanel: some View {
        Group {
            if vm.allApps.isEmpty {
                ControlCard {
                    VStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 24))
                        Text(vm.status == .connected ? "Cargando las apps del TV…"
                                                     : "Conecta el TV para ver sus apps.")
                            .font(.footnote)
                    }
                    .foregroundStyle(Color.faint)
                    .frame(maxWidth: .infinity)
                    .frame(height: 134)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                              spacing: 14) {
                        ForEach(vm.apps) { app in
                            let running = vm.runningAppIDs.contains(app.id)
                            AppTile(app: app,
                                    isVisible: vm.visibleAppID == app.id,
                                    isRunning: running) {
                                vm.launch(app)
                            }
                            // Mantén presionada una app para cerrarla o quitarla.
                            .contextMenu {
                                Button { vm.launch(app) } label: {
                                    Label("Abrir", systemImage: "play.fill")
                                }
                                if running {
                                    Button(role: .destructive) { vm.close(app) } label: {
                                        Label("Cerrar en el TV", systemImage: "xmark.circle")
                                    }
                                }
                                if vm.runningAppIDs.count > 1 {
                                    Button(role: .destructive) { vm.closeAllApps() } label: {
                                        Label("Cerrar todas las abiertas", systemImage: "xmark.square")
                                    }
                                }
                                Button { vm.hideApp(app.id) } label: {
                                    Label("Quitar del control", systemImage: "minus.circle")
                                }
                                Button { showAppsEditor = true } label: {
                                    Label("Editar apps…", systemImage: "pencil")
                                }
                            }
                        }
                        editTile
                    }
                    .padding(.vertical, 6)
                }
                .frame(maxHeight: 190)
            }
        }
        .task { await vm.refreshAppStates() }
    }

    /// Última casilla de la cuadrícula: abre el editor de apps.
    private var editTile: some View {
        Button {
            showAppsEditor = true
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
                    .overlay(Image(systemName: "plus").font(.system(size: 22, weight: .semibold)))
                    .foregroundStyle(Color.faint)
                    .frame(width: 60, height: 60)
                Text("Editar")
                    .font(.caption2)
                    .foregroundStyle(Color(white: 0.75))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Editar apps")
    }

    // MARK: - Tarjeta grande (D-pad / trackpad / teclado)

    private var bigCard: some View {
        ControlCard(padding: 0) {
            Group {
                if showKeypad {
                    keypadPage
                } else {
                    pointerPage
                }
            }
            .frame(minHeight: 280, maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Página D-pad / trackpad

    private var pointerPage: some View {
        VStack(spacing: 0) {
            cardHeader

            Group {
                if usesTrackpad {
                    TrackpadView(onMove: { vm.press($0) }, onTap: { vm.press(.enter) })
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                } else {
                    // El D-pad se escala al espacio disponible (máx. 250 pt).
                    GeometryReader { geo in
                        let ring = max(150, min(250, geo.size.width - 60, geo.size.height - 16))
                        dpad(ring: ring)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .transition(.opacity)

            HStack {
                CircleKey(systemImage: "arrow.uturn.backward", size: 50, glyphScale: 0.4) { vm.press(.back) }
                Spacer()
                CircleKey(systemImage: "house.fill", size: 50, glyphScale: 0.4) { vm.press(.home) }
                Spacer()
                CircleKey(systemImage: "line.3.horizontal", size: 50, glyphScale: 0.4) { vm.press(.menu) }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .padding(.top, 16)
    }

    private func dpad(ring: CGFloat) -> some View {
        let center: CGFloat = ring * 0.45
        let arm: CGFloat = ring / 2 - ring * 0.12
        return ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color.keyTop, Color.keyBottom],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().stroke(Color.white.opacity(0.06), lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 12, x: 0, y: 6)
                .frame(width: ring, height: ring)

            dpadArrow("chevron.up",    .up).offset(y: -arm)
            dpadArrow("chevron.down",  .down).offset(y: arm)
            dpadArrow("chevron.left",  .left).offset(x: -arm)
            dpadArrow("chevron.right", .right).offset(x: arm)

            Button { vm.press(.enter) } label: {
                Circle()
                    .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.12)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 5, x: 0, y: 3)
                    .frame(width: center, height: center)
            }
            .buttonStyle(PressableStyle())
        }
        .frame(width: ring, height: ring)
    }

    private func dpadArrow(_ icon: String, _ key: RemoteKey) -> some View {
        Button { vm.press(key) } label: {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.glyph)
                .frame(width: 60, height: 60)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Página teclado numérico

    private var keypadPage: some View {
        VStack(spacing: 18) {
            cardHeader
                .padding(.horizontal, -20)   // la página ya tiene margen lateral

            HStack(spacing: 18) {
                colorKey("A", .red,    Color(red: 0.90, green: 0.20, blue: 0.24))
                colorKey("B", .green,  Color(red: 0.18, green: 0.68, blue: 0.38))
                colorKey("C", .yellow, Color(red: 0.95, green: 0.74, blue: 0.22))
                colorKey("D", .blue,   Color(red: 0.16, green: 0.50, blue: 0.90))
            }

            VStack(spacing: 20) {
                HStack(spacing: 8) { ForEach(1...5, id: \.self) { numKey($0) } }
                HStack(spacing: 8) { ForEach([6, 7, 8, 9, 0], id: \.self) { numKey($0) } }
            }
            .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func colorKey(_ letter: String, _ key: RemoteKey, _ color: Color) -> some View {
        Button { vm.press(key) } label: {
            Circle()
                .fill(color)
                .frame(width: 44, height: 44)
                .overlay(
                    Text(letter)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                )
        }
        .buttonStyle(PressableStyle())
    }

    private func numKey(_ n: Int) -> some View {
        let key = RemoteKey(rawValue: "KEY_\(n)") ?? .key0
        return Button { vm.press(key) } label: {
            Text("\(n)")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Cabecera común de las páginas de la tarjeta grande

    /// Izquierda: cambia entre D-pad y trackpad (el icono muestra el otro modo).
    /// Derecha: muestra u oculta el teclado numérico.
    private var cardHeader: some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if showKeypad { showKeypad = false } else { usesTrackpad.toggle() }
                }
            } label: {
                Image(systemName: leftHeaderIcon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.faint)
                    .frame(width: 38, height: 32)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(showKeypad ? "Volver" : (usesTrackpad ? "Usar flechas" : "Usar trackpad"))

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showKeypad.toggle() }
            } label: {
                Text("123")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(showKeypad ? .white : Color.faint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(showKeypad ? 0.12 : 0.06))
                    .clipShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 20)
    }

    private var leftHeaderIcon: String {
        if showKeypad { return usesTrackpad ? "rectangle" : "arrow.up.and.down.and.arrow.left.and.right" }
        return usesTrackpad ? "arrow.up.and.down.and.arrow.left.and.right" : "rectangle"
    }
}

#Preview {
    ContentView()
}
