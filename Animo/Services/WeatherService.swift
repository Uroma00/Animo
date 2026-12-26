import Foundation

/// Weather from Open-Meteo. It stays off until you choose a city:
/// only the city's position is sent, never yours.
final class WeatherService {
    private let store: WeatherStore
    private let prefs: Preferences
    private var loop: Task<Void, Never>?

    init(store: WeatherStore, prefs: Preferences) {
        self.store = store
        self.prefs = prefs
    }

    func start() {
        loop?.cancel()
        store.city = prefs.weatherCity
        guard !prefs.weatherCity.isEmpty else {
            store.report = nil
            return
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(self?.store.report == nil ? 120 : 1800))
            }
        }
    }

    struct Place: Decodable, Identifiable, Hashable, Sendable {
        var id: Int
        var name: String
        var admin1: String?
        var country: String?
        var latitude: Double
        var longitude: Double

        var detail: String { [admin1, country].compactMap { $0 }.joined(separator: ", ") }
    }

    static func search(_ query: String) async -> [Place] {
        struct Response: Decodable { var results: [Place]? }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [.init(name: "name", value: query), .init(name: "count", value: "5"), .init(name: "language", value: "en")]
        guard let url = components.url, let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        return (try? JSONDecoder().decode(Response.self, from: data))?.results ?? []
    }

    func choose(_ place: Place?) {
        prefs.weatherCity = place?.name ?? ""
        // Two decimals are enough for the weather, about one kilometer.
        prefs.weatherLatitude = ((place?.latitude ?? 0) * 100).rounded() / 100
        prefs.weatherLongitude = ((place?.longitude ?? 0) * 100).rounded() / 100
        store.report = nil
        start()
    }

    private func refresh() async {
        struct Response: Decodable {
            struct Current: Decodable { var temperature_2m: Double; var weather_code: Int; var is_day: Int }
            var current: Current
        }
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(prefs.weatherLatitude)),
            .init(name: "longitude", value: String(prefs.weatherLongitude)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
        ]
        guard let url = components.url, let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(Response.self, from: data)
        else { return }
        // In the unit chosen in System Settings.
        let temperature = Measurement(value: response.current.temperature_2m, unit: UnitTemperature.celsius).converted(to: UnitTemperature(forLocale: .current))
        store.report = .init(temperature: Int(temperature.value.rounded()), code: response.current.weather_code, isDay: response.current.is_day == 1)
    }
}
