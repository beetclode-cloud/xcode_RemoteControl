import Foundation

/// Códigos de tecla del protocolo de control remoto de los televisores Samsung (Tizen).
/// Se envían tal cual en el campo `DataOfCmd` del WebSocket.
enum RemoteKey: String, CaseIterable {
    // Encendido / fuentes / menús
    case power   = "KEY_POWER"
    case source  = "KEY_SOURCE"
    case home    = "KEY_HOME"
    case menu    = "KEY_MENU"
    case back    = "KEY_RETURN"
    case exit    = "KEY_EXIT"
    case info    = "KEY_INFO"

    // Direccional
    case up      = "KEY_UP"
    case down    = "KEY_DOWN"
    case left    = "KEY_LEFT"
    case right   = "KEY_RIGHT"
    case enter   = "KEY_ENTER"

    // Volumen
    case volumeUp   = "KEY_VOLUP"
    case volumeDown = "KEY_VOLDOWN"
    case mute       = "KEY_MUTE"

    // Canales
    case channelUp   = "KEY_CHUP"
    case channelDown = "KEY_CHDOWN"
    case channelList = "KEY_CH_LIST"

    // Reproducción
    case play    = "KEY_PLAY"
    case pause   = "KEY_PAUSE"
    case stop    = "KEY_STOP"
    case rewind  = "KEY_REWIND"
    case forward = "KEY_FF"

    // Botones de color (A / B / C / D)
    case red    = "KEY_RED"
    case green  = "KEY_GREEN"
    case yellow = "KEY_YELLOW"
    case blue   = "KEY_BLUE"

    // Teclado numérico
    case key0 = "KEY_0"
    case key1 = "KEY_1"
    case key2 = "KEY_2"
    case key3 = "KEY_3"
    case key4 = "KEY_4"
    case key5 = "KEY_5"
    case key6 = "KEY_6"
    case key7 = "KEY_7"
    case key8 = "KEY_8"
    case key9 = "KEY_9"
}
