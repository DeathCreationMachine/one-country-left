import Foundation

struct Country: Identifiable, Hashable, Decodable {
    let id: String          // ISO 3166-1 alpha-2
    let name: String
    let centroid: [Double]  // [longitude, latitude]
    let polygons: [[[Double]]] // rings of [longitude, latitude] points

    enum CodingKeys: String, CodingKey {
        case id, name
        case centroid = "c"
        case polygons = "p"
    }

    var flag: String {
        var scalars = String.UnicodeScalarView()
        for scalar in id.unicodeScalars {
            if let flagScalar = UnicodeScalar(127397 + scalar.value) {
                scalars.append(flagScalar)
            }
        }
        return String(scalars)
    }

    var longitude: Double { centroid.first ?? 0 }
    var latitude: Double { centroid.count > 1 ? centroid[1] : 0 }
    var hasPolygon: Bool { !polygons.isEmpty }
}

struct VoteTally: Identifiable, Hashable {
    let countryID: String
    let votes: Int
    var id: String { countryID }
}

struct RevealResult: Identifiable, Hashable {
    let day: Int
    let eliminatedID: String? // nil = zero-vote day, nobody went out
    let topFive: [VoteTally]
    let totalVotes: Int
    let guessCorrectPercent: Int
    var id: Int { day }
}

struct FeedItem: Identifiable, Hashable {
    let id: UUID
    let fromCountryID: String
    let targetCountryID: String
    let date: Date
}

/// Deterministic RNG so every install simulates the same season.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// Uniform in [0, 1).
    mutating func nextDouble() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
    mutating func nextInt(_ upperBound: Int) -> Int {
        if upperBound <= 0 { return 0 }
        return Int(next() % UInt64(upperBound))
    }
}

func stableHash(_ string: String) -> UInt64 {
    var hash: UInt64 = 1469598103934665603
    for byte in string.utf8 {
        hash ^= UInt64(byte)
        hash &*= 1099511628211
    }
    return hash
}
