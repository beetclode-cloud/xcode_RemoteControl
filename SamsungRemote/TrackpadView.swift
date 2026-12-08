import SwiftUI

/// Superficie táctil tipo trackpad, como la de SmartThings: deslizar el dedo
/// mueve el cursor del TV con las flechas (una pulsación por cada tramo
/// recorrido) y un toque es OK.
struct TrackpadView: View {
    let onMove: (RemoteKey) -> Void
    let onTap: () -> Void

    /// Distancia que hay que recorrer para enviar una flecha.
    private let step: CGFloat = 38

    @State private var consumed: CGSize = .zero
    @State private var sentAny = false
    @State private var touching = false

    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color.white.opacity(touching ? 0.07 : 0.035))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 26, weight: .regular))
                    Text("Desliza para moverte\nToca para OK")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(Color.faint.opacity(0.7))
                .opacity(touching ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: touching)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        touching = true
                        let dx = value.translation.width - consumed.width
                        let dy = value.translation.height - consumed.height
                        if abs(dx) >= step, abs(dx) > abs(dy) {
                            move(dx > 0 ? .right : .left)
                            consumed.width += dx > 0 ? step : -step
                            consumed.height = value.translation.height
                        } else if abs(dy) >= step, abs(dy) > abs(dx) {
                            move(dy > 0 ? .down : .up)
                            consumed.height += dy > 0 ? step : -step
                            consumed.width = value.translation.width
                        }
                    }
                    .onEnded { value in
                        let t = value.translation
                        if !sentAny {
                            if abs(t.width) < 10, abs(t.height) < 10 {
                                Haptics.tap()
                                onTap()
                            } else if max(abs(t.width), abs(t.height)) >= 18 {
                                // Un deslizamiento corto y rápido cuenta como una flecha.
                                move(abs(t.width) > abs(t.height)
                                     ? (t.width > 0 ? .right : .left)
                                     : (t.height > 0 ? .down : .up))
                            }
                        }
                        consumed = .zero
                        sentAny = false
                        touching = false
                    }
            )
    }

    private func move(_ key: RemoteKey) {
        sentAny = true
        Haptics.tap()
        onMove(key)
    }
}
