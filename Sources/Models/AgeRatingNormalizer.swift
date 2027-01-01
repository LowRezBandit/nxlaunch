import Foundation

/// Normalized age-restriction metadata derived from ESRB or regional store ratings.
struct NormalizedAgeRating: Equatable, Sendable {
    let code: String?
    let minimumAge: Int?
}

/// Normalizes raw store and TitleDB rating values into a consistent rating code
/// and generic `minimumAge` suitable for profile-based age restrictions.
enum AgeRatingNormalizer {
    private static let esrbMapping: [String: (code: String, minimumAge: Int?)] = [
        "EC": ("EC", 0),
        "EARLY CHILDHOOD": ("EC", 0),
        "E": ("E", 0),
        "EVERYONE": ("E", 0),
        "E10+": ("E10+", 10),
        "E10": ("E10+", 10),
        "EVERYONE 10+": ("E10+", 10),
        "EVERYONE 10 AND OLDER": ("E10+", 10),
        "T": ("T", 13),
        "TEEN": ("T", 13),
        "M": ("M", 17),
        "MATURE": ("M", 17),
        "MATURE 17+": ("M", 17),
        "AO": ("AO", 18),
        "ADULTS ONLY": ("AO", 18),
        "ADULTS ONLY 18+": ("AO", 18),
        "RP": ("RP", nil),
        "RATING PENDING": ("RP", nil),
    ]

    private static let ceroMapping: [String: (code: String, minimumAge: Int)] = [
        "CERO A": ("CERO A", 0),
        "CERO B": ("CERO B", 13),
        "CERO C": ("CERO C", 17),
        "CERO D": ("CERO D", 17),
        "CERO Z": ("CERO Z", 18),
        "CERO: A": ("CERO A", 0),
        "CERO: B": ("CERO B", 13),
        "CERO: C": ("CERO C", 17),
        "CERO: D": ("CERO D", 17),
        "CERO: Z": ("CERO Z", 18),
    ]

    /// Maps a raw regional age number (e.g., PEGI/USK/CERO) to the nearest ESRB `ProfileAgeLimit` bucket.
    static func bucketedMinimumAge(for rawAge: Int) -> Int {
        switch rawAge {
        case ...6: 0
        case 7 ... 10: 10
        case 11 ... 13: 13
        case 14 ... 17: 17
        default: 18
        }
    }

    /// Normalizes a raw rating string (e.g., `"ESRB T"`, `"Everyone 10+"`, `"CERO B"`, `"PEGI 12"`, `"USK 16"`).
    static func normalize(code rawCode: String?) -> NormalizedAgeRating {
        guard let rawCode else {
            return NormalizedAgeRating(code: nil, minimumAge: nil)
        }

        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return NormalizedAgeRating(code: nil, minimumAge: nil)
        }

        var normalizedKey = trimmed.uppercased()
        for prefix in ["ESRB:", "ESRB "] where normalizedKey.hasPrefix(prefix) {
            normalizedKey = String(normalizedKey.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let match = esrbMapping[normalizedKey] {
            return NormalizedAgeRating(code: match.code, minimumAge: match.minimumAge)
        }

        let collapsedWhitespace = normalizedKey
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        if let match = ceroMapping[collapsedWhitespace] {
            return NormalizedAgeRating(code: match.code, minimumAge: match.minimumAge)
        }

        // Generic numeric fallback for regional ratings (e.g., PEGI 3/7/12/16/18, USK 0/6/12/16/18).
        let digits = normalizedKey.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if digits.count == 1, let age = digits.first, (0 ... 21).contains(age) {
            return NormalizedAgeRating(code: trimmed, minimumAge: bucketedMinimumAge(for: age))
        }

        return NormalizedAgeRating(code: trimmed, minimumAge: nil)
    }

    /// Normalizes TitleDB's integer `rating` field into a generic `minimumAge` and ESRB code.
    static func normalizeTitleDBRating(_ rating: Int?) -> NormalizedAgeRating {
        guard let rating, rating >= 0 else {
            return NormalizedAgeRating(code: nil, minimumAge: nil)
        }

        switch rating {
        case 0 ... 6:
            return NormalizedAgeRating(code: "E", minimumAge: 0)
        case 10:
            return NormalizedAgeRating(code: "E10+", minimumAge: 10)
        case 13:
            return NormalizedAgeRating(code: "T", minimumAge: 13)
        case 17:
            return NormalizedAgeRating(code: "M", minimumAge: 17)
        case 18:
            return NormalizedAgeRating(code: "AO", minimumAge: 18)
        default:
            return NormalizedAgeRating(code: "\(rating)+", minimumAge: rating)
        }
    }

    /// Trims, filters empty values, and preserves order while deduplicating content descriptors.
    static func normalizeDescriptors(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }
}
