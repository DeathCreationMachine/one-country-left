import Foundation

private struct CountryFile: Decodable {
    let countries: [Country]
}

enum CountryData {
    /// 196 countries with simplified Natural Earth 50m polygons bundled in
    /// countries.json (see README for source/licence). Loaded once.
    static let all: [Country] = load()
    static let byID: [String: Country] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static func load() -> [Country] {
        guard let url = Bundle.main.url(forResource: "countries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(CountryFile.self, from: data) else {
            return []
        }
        return file.countries
    }
}
