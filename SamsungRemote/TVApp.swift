import Foundation

/// Una app instalada en el televisor.
struct TVApp: Identifiable, Equatable {
    let id: String
    var name: String
    /// 2 = app normal (se abre con DEEP_LINK); otros valores, NATIVE_LAUNCH.
    var appType: Int = 2
    var iconPath: String? = nil
    var iconData: Data? = nil
    /// Icono en la tienda de Samsung (para apps del catálogo).
    var iconURL: URL? = nil
}

/// Entrada del catálogo de apps conocidas.
struct CatalogApp {
    let name: String
    let ids: [String]
    let icon: String?
}

/// API REST del televisor (puerto 8001). No necesita emparejamiento: sirve para
/// leer la MAC, saber qué apps están instaladas o abiertas, y lanzarlas.
enum TVRest {

    /// Apps conocidas con sus IDs de Tizen (algunas tienen varios según el año del
    /// TV) y su icono oficial de la tienda de Samsung. Se comprueba cuáles están
    /// instaladas, porque los TV de 2021+ ya no entregan su lista completa.
    /// Fuente: listas comunitarias de IDs (samsung-tv-ws-api y cherpake.com).
    static let catalog: [CatalogApp] = [
        CatalogApp(name: "Netflix", ids: ["3201907018807", "11101200001"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201907018807/icon_198x198_20220913014109378.png"),
        CatalogApp(name: "YouTube", ids: ["111299001912"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/111299001912/icon_198x198_20170921013733000.png"),
        CatalogApp(name: "Prime Video", ids: ["3201910019365", "3201512006785"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201910019365/icon_198x198_20230604091402467.png"),
        CatalogApp(name: "Disney+", ids: ["3202204027038", "3202009021709", "3201901017640"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201901017640/icon_198x198_20240417014647928.png"),
        CatalogApp(name: "HBO Max", ids: ["3202301029760"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202301029760/icon_198x198_20230504045632984.png"),
        CatalogApp(name: "Paramount+", ids: ["3202110025305", "3201710014981"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201710014981/icon_198x198_20220110073425813.png"),
        CatalogApp(name: "Crunchyroll", ids: ["3202302030097"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202302030097/icon_198x198_20240729082452564.png"),
        CatalogApp(name: "Apple TV", ids: ["3201807016597"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201807016597/icon_198x198_20210716072735455.png"),
        CatalogApp(name: "Spotify", ids: ["3201606009684"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201606009684/icon_198x198_20210901091547082.png"),
        CatalogApp(name: "Internet", ids: ["3202010022079", "3201907018784", "org.tizen.browser"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202010022079/icon_198x198_20240104061606698.png"),
        CatalogApp(name: "Amazon Music", ids: ["3201710014874"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201710014874/icon_198x198_20221109064337256.png"),
        CatalogApp(name: "Apple Music", ids: ["3201908019041"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201908019041/icon_198x198_20211111105954759.png"),
        CatalogApp(name: "BritBox", ids: ["3201909019175", "3201905018484"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201905018484/icon_198x198_20240408122301380.png"),
        CatalogApp(name: "DAZN", ids: ["3201806016390"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201806016390/icon_198x198_20240529034626589.png"),
        CatalogApp(name: "Deezer", ids: ["3201608010191"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201608010191/icon_198x198_20231211120211353.png"),
        CatalogApp(name: "Discovery+", ids: ["3202006021105", "3201803015944"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202006021105/icon_198x198_20210706050608049.png"),
        CatalogApp(name: "Fandango at Home - Vudu", ids: ["111012010001"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/111012010001/icon_198x198_20240719044257230.png"),
        CatalogApp(name: "Fox Sports", ids: ["3201911019625"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201911019625/icon_198x198_20240125104754061.png"),
        CatalogApp(name: "GeForce NOW", ids: ["3202102023078"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202102023078/icon_198x198_20220906073028108.png"),
        CatalogApp(name: "Hulu", ids: ["3201601007625"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201601007625/icon_198x198_20210817064127438.png"),
        CatalogApp(name: "IPTV Smarters Pro", ids: ["3202009021808"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202009021808/icon_198x198_20210921110356722.png"),
        CatalogApp(name: "MLB", ids: ["3201603008210"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201603008210/icon_198x198_20210720063811032.png"),
        CatalogApp(name: "PBS Kids", ids: ["3201809016952"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201809016952/icon_198x198_20221114030602994.png"),
        CatalogApp(name: "Peacock TV", ids: ["3202006020991"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202006020991/icon_198x198_20240814045843629.png"),
        CatalogApp(name: "Plex", ids: ["3201512006963"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201512006963/icon_198x198_20220526120536805.png"),
        CatalogApp(name: "Pluto TV", ids: ["3201808016802"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201808016802/icon_198x198_20240830071201812.png"),
        CatalogApp(name: "Red Bull TV", ids: ["3201602007756"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201602007756/icon_198x198_20220801040018251.png"),
        CatalogApp(name: "Sling TV", ids: ["3201707014448"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201707014448/icon_198x198_20240402012117519.png"),
        CatalogApp(name: "SmartOne IPTV", ids: ["3202102022877"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202102022877/icon_198x198_20210905122250777.png"),
        CatalogApp(name: "TikTok", ids: ["3202008021577"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202008021577/icon_198x198_20210723104707466.png"),
        CatalogApp(name: "Tubi", ids: ["3201504001965"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201504001965/icon_198x198_20240325061652171.png"),
        CatalogApp(name: "Twitch", ids: ["3202203026841"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202203026841/icon_198x198_20220406091057005.png"),
        CatalogApp(name: "Xbox", ids: ["3202203026799"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202203026799/icon_198x198_20220609112120450.png"),
        CatalogApp(name: "Xfinity Stream", ids: ["3201803015836"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201803015836/icon_198x198_20220908042704281.png"),
        CatalogApp(name: "YouTube TV", ids: ["3201707014489"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201707014489/icon_198x198_20190507153712000.png"),
        CatalogApp(name: "ZEE5", ids: ["3201810017104"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3201810017104/icon_198x198_20210908064150405.png"),
        CatalogApp(name: "Mercado Play", ids: ["3202502038731"], icon: "https://d1oxlq5h9kq8q5.cloudfront.net/tvstore/contents/3202502038731/icon_198x198_20251128040108508.png"),
        CatalogApp(name: "YouTube Kids", ids: ["3201611010983"], icon: nil),
        CatalogApp(name: "DIRECTV GO", ids: ["3201907018786"], icon: nil),
        CatalogApp(name: "Estadio TNT Sports", ids: ["3201712015454"], icon: nil),
        CatalogApp(name: "ESPN", ids: ["3201708014618"], icon: nil),
        CatalogApp(name: "Movistar TV", ids: ["111299001957"], icon: nil),
        CatalogApp(name: "globoplay", ids: ["3201908019022"], icon: nil),
    ]

    struct AppState {
        let name: String
        let running: Bool
        let visible: Bool
    }

    private static func request(_ url: URL, method: String = "GET", timeout: TimeInterval = 4) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.httpMethod = method
        return r
    }

    /// MAC Wi-Fi del televisor (para encenderlo con Wake-on-LAN).
    static func deviceMAC(host: String) async -> String? {
        guard
            let url = URL(string: "http://\(host):8001/api/v2/"),
            let result = try? await URLSession.shared.data(for: request(url)),
            let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
            let device = json["device"] as? [String: Any],
            let mac = device["wifiMac"] as? String, !mac.isEmpty
        else { return nil }
        return mac.uppercased()
    }

    /// `true` si el TV está encendido y listo (no en espera ni arrancando).
    static func isAwake(host: String) async -> Bool {
        guard
            let url = URL(string: "http://\(host):8001/api/v2/"),
            let result = try? await URLSession.shared.data(for: request(url, timeout: 2)),
            (result.1 as? HTTPURLResponse)?.statusCode == 200,
            let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any]
        else { return false }
        // Los TV de 2019+ dicen "on" o "standby"; los anteriores no lo dicen.
        let power = (json["device"] as? [String: Any])?["PowerState"] as? String
        return power == nil || power == "on"
    }

    /// Nombre e icono oficiales de una app, leídos de su ficha en la web de
    /// apps de Samsung (sirve para cualquier app de la tienda).
    static func storeInfo(id: String) async -> (name: String, icon: URL?)? {
        for region in ["cl", "co", "us"] {
            guard
                let url = URL(string: "https://www.samsung.com/\(region)/tvs/smart-tv/samsung-tv-apps-detail/?appId=\(id)"),
                let result = try? await URLSession.shared.data(for: request(url, timeout: 12)),
                let html = String(data: result.0, encoding: .utf8),
                let name = firstMatch(in: html, pattern: #"personalize-apps__detail-title[^>]*>([^<]+)<"#)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                !name.isEmpty
            else { continue }
            let icon = firstMatch(in: html,
                                  pattern: #"(https?://[^"']*/tvstore/contents/\#(id)/icon_198x198_[0-9]+\.png)"#)
                .map { $0.replacingOccurrences(of: "http://", with: "https://") }
                .flatMap(URL.init(string:))
            // "Spotify - Music and Podcasts" → "Spotify"
            var short = name.replacingOccurrences(of: "&amp;", with: "&")
            for sep in [" - ", " – ", " — ", ": "] {
                if let r = short.range(of: sep) { short = String(short[..<r.lowerBound]) }
            }
            return (short, icon)
        }
        return nil
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard
            let regex = try? NSRegularExpression(pattern: pattern),
            let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text)
        else { return nil }
        return String(text[r])
    }

    /// Cierra una app abierta en el TV (también las que quedan en segundo plano).
    @discardableResult
    static func close(host: String, id: String) async -> Bool {
        guard
            let url = URL(string: "http://\(host):8001/api/v2/applications/\(id)"),
            let result = try? await URLSession.shared.data(for: request(url, method: "DELETE")),
            let http = result.1 as? HTTPURLResponse
        else { return false }
        return (200..<300).contains(http.statusCode)
    }

    /// Estado de una app; `nil` si no está instalada.
    static func appState(host: String, id: String) async -> AppState? {
        guard
            let url = URL(string: "http://\(host):8001/api/v2/applications/\(id)"),
            let result = try? await URLSession.shared.data(for: request(url)),
            (result.1 as? HTTPURLResponse)?.statusCode == 200,
            let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any]
        else { return nil }
        return AppState(name: json["name"] as? String ?? id,
                        running: json["running"] as? Bool ?? false,
                        visible: json["visible"] as? Bool ?? false)
    }

    /// Abre una app en el televisor.
    @discardableResult
    static func launch(host: String, id: String) async -> Bool {
        guard
            let url = URL(string: "http://\(host):8001/api/v2/applications/\(id)"),
            let result = try? await URLSession.shared.data(for: request(url, method: "POST")),
            let http = result.1 as? HTTPURLResponse
        else { return false }
        return (200..<300).contains(http.statusCode)
    }
}
