import SwiftUI

// MARK: - Paleta (estilo SmartThings: negro + tarjetas grises + botones con relieve)

extension Color {
    /// Fondo de las tarjetas.
    static let cardBG   = Color(red: 0.102, green: 0.102, blue: 0.110)   // ~#1A1A1C
    /// Parte alta del degradado de los botones circulares (luz arriba).
    static let keyTop   = Color(red: 0.247, green: 0.247, blue: 0.259)   // ~#3F3F42
    /// Parte baja del degradado (sombra abajo).
    static let keyBottom = Color(red: 0.149, green: 0.149, blue: 0.161)  // ~#262629
    /// Color de los iconos sobre los botones.
    static let glyph    = Color(white: 0.82)
    /// Gris tenue para etiquetas ("VOL", "123"…).
    static let faint    = Color(white: 0.50)
}

// MARK: - Botón circular con relieve (neumórfico)

struct CircleKey: View {
    var systemImage: String? = nil
    var title: String? = nil
    var glyphColor: Color = .glyph
    var size: CGFloat = 60
    var glyphScale: CGFloat = 0.36
    /// Botón hundido (p. ej. silenciar): más oscuro y sin sombra saliente.
    var recessed: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: recessed
                                ? [Color.keyBottom, Color(white: 0.09)]
                                : [Color.keyTop, Color.keyBottom],
                            startPoint: .top, endPoint: .bottom)
                    )
                    .overlay(
                        Circle().stroke(
                            LinearGradient(colors: [.white.opacity(recessed ? 0.04 : 0.14), .clear],
                                           startPoint: .top, endPoint: .center),
                            lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(recessed ? 0 : 0.55),
                            radius: recessed ? 0 : 6, x: 0, y: recessed ? 0 : 4)
                glyph
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(PressableStyle())
    }

    @ViewBuilder private var glyph: some View {
        if let systemImage {
            Image(systemName: systemImage)
                .font(.system(size: size * glyphScale, weight: .semibold))
                .foregroundStyle(glyphColor)
        } else if let title {
            Text(title)
                .font(.system(size: size * glyphScale, weight: .medium))
                .foregroundStyle(glyphColor)
        }
    }
}

// MARK: - Tarjeta contenedora redondeada

struct ControlCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity)
            .background(Color.cardBG)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// Encoge y atenúa el botón mientras se mantiene pulsado, y dispara el háptico
/// en el instante de pulsar (no al soltar), para que la respuesta se sienta
/// inmediata.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6),
                       value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { pressed in
                if pressed { Haptics.tap() }
            }
    }
}

// MARK: - Icono de una app del televisor

struct AppTile: View {
    let app: TVApp
    var isVisible = false
    var isRunning = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                AppIcon(app: app)
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(isVisible ? Color.green : Color.white.opacity(0.08),
                                    lineWidth: isVisible ? 2.5 : 1)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        if isRunning && !isVisible {
                            Circle().fill(Color.green).frame(width: 9, height: 9)
                                .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                .offset(x: 3, y: 3)
                        }
                    }
                Text(app.name)
                    .font(.caption2)
                    .foregroundStyle(Color(white: 0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Icono de la app (de la tienda de Samsung) o, si no hay, sus iniciales.
struct AppIcon: View {
    let app: TVApp

    var body: some View {
        if let data = app.iconData, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            // Sin icono: iniciales sobre un color estable por app.
            GeometryReader { geo in
                ZStack {
                    Rectangle().fill(monogramColor)
                    Text(initials)
                        .font(.system(size: geo.size.width * 0.33, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private var initials: String {
        let words = app.name.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    private var monogramColor: Color {
        let palette: [Color] = [
            Color(red: 0.80, green: 0.15, blue: 0.18), Color(red: 0.16, green: 0.45, blue: 0.85),
            Color(red: 0.13, green: 0.60, blue: 0.40), Color(red: 0.50, green: 0.30, blue: 0.80),
            Color(red: 0.90, green: 0.50, blue: 0.15), Color(red: 0.20, green: 0.55, blue: 0.65),
        ]
        let sum = app.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}

// MARK: - Presentación del estado de conexión

extension SamsungTVClient.Status {
    var shortText: String {
        switch self {
        case .disconnected:            return "Sin conexión"
        case .connecting:              return "Conectando…"
        case .waitingForAuthorization: return "Permite en el TV"
        case .connected:               return "Conectado"
        case .failed:                  return "Error"
        }
    }

    var detailText: String {
        switch self {
        case .disconnected:            return "No conectado al televisor."
        case .connecting:              return "Conectando con el televisor…"
        case .waitingForAuthorization: return "Acepta el aviso «Permitir» en el TV. Si lo aceptas desde otra app, vuelve aquí en menos de 30 s."
        case .connected:               return "Conectado. El control está listo."
        case .failed(let message):     return message
        }
    }

    var color: Color {
        switch self {
        case .connected:               return .green
        case .connecting,
             .waitingForAuthorization: return .orange
        case .failed:                  return .red
        case .disconnected:            return .gray
        }
    }
}
