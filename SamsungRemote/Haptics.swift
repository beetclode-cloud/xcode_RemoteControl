import UIKit

/// Retroalimentación háptica al pulsar un botón del control.
///
/// Usa un generador `.rigid` preparado de antemano para que el "clic" se sienta
/// nítido y sin retraso, y lo vuelve a preparar tras cada uso.
enum Haptics {
    private static let generator: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .rigid)
        g.prepare()
        return g
    }()

    /// Clic firme en el momento de pulsar.
    static func tap() {
        generator.impactOccurred(intensity: 0.95)
        generator.prepare()   // listo para la siguiente pulsación, sin latencia
    }
}
