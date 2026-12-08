# Control TV — remoto nativo para Samsung (iOS)

App iOS nativa (SwiftUI) que controla un televisor Samsung **directo por la red local**
mediante el WebSocket del propio TV (`wss://<ip>:8002`). No pasa por la nube de
SmartThings, así que cada pulsación es casi instantánea y **reconecta solo** al
desbloquear el teléfono.

## Qué incluye

- **Interfaz estilo SmartThings**: fondo negro, tarjetas redondeadas y botones circulares
  con relieve. Tarjeta de **VOL** (+ / − / silenciar), tarjeta de **reproducción**
  (play-pausa, retroceder, avanzar), y una tarjeta grande **deslizable** entre el
  **D-pad** (con OK central y back/home/menú) y el **teclado numérico** (botones de
  color A/B/C/D + dígitos).
- **Háptico nítido** en el instante de pulsar cada botón.
- **Descubrimiento automático** del TV por Bonjour/mDNS (`_samsungmsf._tcp`): no
  necesitas buscar la IP a mano.
- Reconexión automática al volver a primer plano (`scenePhase`).
- Guarda el *token* del TV: solo pide permiso la primera vez.
- Wake-on-LAN opcional (MAC) para encender el TV apagado del todo.
- Retroalimentación háptica al pulsar.

---

## Requisitos

- **Xcode** (gratis en la Mac App Store). En este Mac solo están las *Command Line
  Tools*, por eso aún no se puede compilar.
- Un **Apple ID** (sirve el gratuito) para firmar la app e instalarla en el iPhone.
- iPhone con **iOS 16 o superior**.
- iPhone y TV en la **misma red Wi-Fi**.

---

## Instalación paso a paso

1. **Instala Xcode** desde la App Store y ábrelo una vez (acepta la licencia; si te
   lo pide en terminal: `sudo xcodebuild -license accept`).
2. Abre **`SamsungRemote.xcodeproj`** (doble clic).
3. En el navegador de proyecto, selecciona el proyecto → target **SamsungRemote** →
   pestaña **Signing & Capabilities**:
   - Marca **Automatically manage signing**.
   - En **Team**, elige tu Apple ID (si no aparece: *Add an Account…*).
   - Cambia **Bundle Identifier** a algo único, p. ej. `com.tunombre.controltv`.
4. Conecta el iPhone por cable y acepta *Confiar en este equipo*.
5. Arriba, elige tu iPhone como destino y pulsa **▶︎ Run** (⌘R).
6. La primera vez, en el iPhone: **Ajustes › General › VPN y gestión de dispositivos**
   → confía en tu certificado de desarrollador.
   > Con Apple ID gratuito la app **caduca a los 7 días** y hay que volver a instalarla
   > (⌘R). Con cuenta de pago (99 USD/año) dura un año.

---

## Primer uso

1. Abre la app → botón **⚙︎ Ajustes**. Al abrir, busca el TV en la red automáticamente.
2. Si aparece tu televisor en **«Buscar en la red»**, tócalo y listo. Si no, escribe la
   **IP del TV** a mano: la ves en el televisor en
   *Ajustes › General › Red › Estado de la red* (o en tu router).
3. (Opcional) Escribe la **MAC** del TV (misma pantalla de estado de red) para poder
   encenderlo apagado del todo.
4. Pulsa **Conectar**. En la pantalla del TV aparecerá un aviso para **permitir** el
   control remoto: acéptalo. La app guarda el permiso y no lo vuelve a pedir.
5. iOS pedirá permiso de **red local** la primera vez: acéptalo.

---

## Si algo no conecta

- **TV y teléfono deben estar en la misma Wi-Fi.**
- Activa el control por IP en el TV:
  *Ajustes › General (o Conexión) › Administrador de dispositivos externos ›
  Device Connect Manager* → permitir dispositivos / notificación de acceso.
- **Modelos antiguos (anteriores a 2016)** usan `ws://<ip>:8001` sin cifrado en vez de
  `wss://<ip>:8002`. Si es tu caso, en `SamsungTVClient.swift` cambia el esquema/puerto
  a `ws://\(host):8001`. (Dímelo y te dejo una versión que detecta ambos.)
- Si el TV cerró la sesión, borra el permiso en el propio televisor y vuelve a conectar.

---

## Si el proyecto no abre bien en Xcode (plan B)

El `.xcodeproj` se escribió a mano (no pude compilarlo aquí sin Xcode). Si Xcode se
queja al abrirlo, es trivial recrearlo:

1. Xcode › **File › New › Project… › iOS › App**. Nombre `SamsungRemote`, interfaz
   **SwiftUI**, lenguaje **Swift**.
2. Borra los archivos `ContentView.swift` y `SamsungRemoteApp.swift` que crea la plantilla.
3. Arrastra a la carpeta del target **todos los `.swift`** y **`Assets.xcassets`** de
   la carpeta `SamsungRemote/` de este proyecto.
4. En el target, añade al Info estas claves (Info tab):
   - `NSLocalNetworkUsageDescription` → *"Se conecta a tu televisor en la red local."*
   - `App Transport Security Settings › Allow Arbitrary Loads` → **YES**.
5. Build & Run.

---

## Estructura del código

| Archivo | Función |
|---|---|
| `SamsungTVClient.swift` | WebSocket al TV, confianza del certificado, token, estado |
| `TVDiscovery.swift` | Descubrimiento del TV por Bonjour/mDNS |
| `RemoteKey.swift` | Códigos de tecla del protocolo Tizen |
| `WakeOnLAN.swift` | Magic packet UDP para encender el TV |
| `RemoteViewModel.swift` | Une cliente + ajustes (IP/MAC), acciones de la UI |
| `ContentView.swift` | Pantalla principal: tarjetas, D-pad y teclado deslizables |
| `SettingsView.swift` | IP, MAC, conectar/desconectar |
| `Components.swift` | Botón circular con relieve, tarjeta, paleta, estado |
| `Haptics.swift` | Clic háptico al pulsar |
