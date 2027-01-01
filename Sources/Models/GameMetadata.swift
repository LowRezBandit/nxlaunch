import Foundation

/// Lightweight per-game metadata fetched directly from Nintendo eShop and cached locally by Title ID.
struct GameMetadata: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 8

    let schemaVersion: Int
    let titleID: String
    let name: String?
    let publisher: String?
    let releaseDate: Int?
    let releaseYearText: String?
    let categories: [String]
    let numberOfPlayers: Int?
    let minimumAge: Int?
    let ageRatingCode: String?
    let ageRatingDescriptors: [String]
    let description: String?
    let bannerURL: URL?
    let screenshotURLs: [URL]
    let fetchedAt: Date

    init(
        schemaVersion: Int = GameMetadata.currentSchemaVersion,
        titleID: String,
        name: String?,
        publisher: String?,
        releaseDate: Int? = nil,
        releaseYearText: String? = nil,
        categories: [String] = [],
        numberOfPlayers: Int? = nil,
        minimumAge: Int? = nil,
        ageRatingCode: String? = nil,
        ageRatingDescriptors: [String] = [],
        description: String?,
        bannerURL: URL?,
        screenshotURLs: [URL],
        fetchedAt: Date
    ) {
        self.schemaVersion = schemaVersion
        self.titleID = titleID
        self.name = name
        self.publisher = publisher
        self.releaseDate = releaseDate
        self.releaseYearText = releaseYearText
        self.categories = categories
        self.numberOfPlayers = numberOfPlayers
        self.minimumAge = minimumAge
        self.ageRatingCode = ageRatingCode
        self.ageRatingDescriptors = ageRatingDescriptors
        self.description = description
        self.bannerURL = bannerURL
        self.screenshotURLs = screenshotURLs
        self.fetchedAt = fetchedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        titleID = try container.decode(String.self, forKey: .titleID)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        publisher = try container.decodeIfPresent(String.self, forKey: .publisher)
        releaseDate = try container.decodeIfPresent(Int.self, forKey: .releaseDate)
        releaseYearText = try container.decodeIfPresent(String.self, forKey: .releaseYearText)
        categories = try container.decodeIfPresent([String].self, forKey: .categories) ?? []
        numberOfPlayers = try container.decodeIfPresent(Int.self, forKey: .numberOfPlayers)
        minimumAge = try container.decodeIfPresent(Int.self, forKey: .minimumAge)
        ageRatingCode = try container.decodeIfPresent(String.self, forKey: .ageRatingCode)
        ageRatingDescriptors = try container.decodeIfPresent([String].self, forKey: .ageRatingDescriptors) ?? []
        description = try container.decodeIfPresent(String.self, forKey: .description)
        bannerURL = try container.decodeIfPresent(URL.self, forKey: .bannerURL)
        screenshotURLs = try container.decodeIfPresent([URL].self, forKey: .screenshotURLs) ?? []
        fetchedAt = try container.decodeIfPresent(Date.self, forKey: .fetchedAt) ?? .distantPast
    }

    /// Formatted release year derived from `releaseYearText` or `YYYYMMDD` integer date.
    var releaseYear: String? {
        if let releaseYearText, !releaseYearText.isEmpty {
            return releaseYearText
        }
        guard let releaseDate, releaseDate >= 19_700_101 else { return nil }
        return String(releaseDate / 10000)
    }

    private static let ageChipLabels: [String: String] = [
        "EC": "Everyone",
        "E": "Everyone",
        "E10+": "Everyone 10+",
        "T": "Teen (13+)",
        "M": "Mature (17+)",
        "AO": "Adults Only (18+)",
        "RP": "Rating Pending",
        "CERO A": "CERO A (All Ages)",
        "CERO B": "CERO B (12+)",
        "CERO C": "CERO C (15+)",
        "CERO D": "CERO D (17+)",
        "CERO Z": "CERO Z (18+)",
    ]

    /// Individual metadata pill labels (publisher, year, genres, player count, age rating).
    var metadataChips: [String] {
        var parts: [String] = []
        if let publisher, !publisher.isEmpty {
            parts.append(publisher)
        }
        if let releaseYear {
            parts.append(releaseYear)
        }
        if !categories.isEmpty {
            parts.append(categories.prefix(2).joined(separator: " · "))
        }
        if let numberOfPlayers, numberOfPlayers > 0 {
            parts.append(numberOfPlayers == 1 ? "1 Player" : "1–\(numberOfPlayers) Players")
        }
        if let ageRatingCode, !ageRatingCode.isEmpty {
            let chip = Self.ageChipLabels[ageRatingCode.uppercased()] ?? ageRatingCode
            parts.append(chip)
        }
        return parts
    }

    /// Single-line summary of publisher, release year, primary genres, and player count.
    var summaryLine: String? {
        let parts = metadataChips
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    /// Description normalized into clean paragraphs so wrapping labels keep structure without hard mid-sentence breaks.
    var cleanDescription: String? {
        guard let description, !description.isEmpty else { return nil }
        let paragraphs = description
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return paragraphs.isEmpty ? nil : paragraphs.joined(separator: "\n")
    }

    /// Extracts metadata, hero banner, and screenshots from a Nintendo eShop product page.
    static func fromNintendoStoreHTML(_ html: String, titleID: String, fetchedAt: Date = Date()) -> GameMetadata? {
        NintendoStoreParser.parse(html, titleID: titleID, fetchedAt: fetchedAt)
    }

    /// Parses a TitleDB JSON object dictionary for a target `titleID`.
    static func fromTitleDBDictionary(_ dict: [String: Any], titleID: String, fetchedAt: Date = Date()) -> GameMetadata {
        let name = (dict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let publisher = (dict["publisher"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let releaseDate = dict["releaseDate"] as? Int
        let categories = (dict["category"] as? [String]) ?? []
        let numberOfPlayers = dict["numberOfPlayers"] as? Int
        let normalizedRating: NormalizedAgeRating = if let rawRating = dict["rating"] as? Int {
            AgeRatingNormalizer.normalizeTitleDBRating(rawRating)
        } else {
            AgeRatingNormalizer.normalize(code: (dict["esrbRating"] as? String) ?? (dict["ratingCode"] as? String))
        }
        let descriptors = AgeRatingNormalizer.normalizeDescriptors((dict["ratingContent"] as? [String]) ?? [])
        let rawDescription = (dict["description"] as? String)?
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let description = (rawDescription?.isEmpty == false) ? rawDescription : nil

        let bannerURL: URL? = (dict["bannerUrl"] as? String).flatMap { URL(string: $0) }
        let screenshotURLs: [URL] = ((dict["screenshots"] as? [String]) ?? [])
            .compactMap { URL(string: $0) }

        return GameMetadata(
            schemaVersion: currentSchemaVersion,
            titleID: titleID.uppercased(),
            name: (name?.isEmpty == false) ? name : nil,
            publisher: (publisher?.isEmpty == false) ? publisher : nil,
            releaseDate: releaseDate,
            categories: categories,
            numberOfPlayers: numberOfPlayers,
            minimumAge: normalizedRating.minimumAge,
            ageRatingCode: normalizedRating.code,
            ageRatingDescriptors: descriptors,
            description: description,
            bannerURL: bannerURL,
            screenshotURLs: screenshotURLs,
            fetchedAt: fetchedAt
        )
    }

    /// Filters a raw TitleDB `US.en.json` data blob for only the requested `titleIDs`.
    static func filterTitleDBData(_ data: Data, matching titleIDs: Set<String>, fetchedAt: Date = Date()) -> [String: GameMetadata] {
        guard !titleIDs.isEmpty else { return [:] }
        let normalizedTargets = Set(titleIDs.map { $0.uppercased() })
        var matched: [String: GameMetadata] = [:]

        autoreleasepool {
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return
            }

            for (_, value) in root {
                guard let entry = value as? [String: Any],
                      let rawID = entry["id"] as? String
                else {
                    continue
                }
                let normalizedID = rawID.uppercased()
                guard normalizedTargets.contains(normalizedID) else { continue }

                let candidate = GameMetadata.fromTitleDBDictionary(entry, titleID: normalizedID, fetchedAt: fetchedAt)
                if let existing = matched[normalizedID] {
                    let existingScore = (existing.bannerURL != nil ? 2 : 0) + (existing.screenshotURLs.isEmpty ? 0 : 1)
                    let candidateScore = (candidate.bannerURL != nil ? 2 : 0) + (candidate.screenshotURLs.isEmpty ? 0 : 1)
                    if candidateScore > existingScore {
                        matched[normalizedID] = candidate
                    }
                } else {
                    matched[normalizedID] = candidate
                }

                if matched.count == normalizedTargets.count {
                    let allHaveBanner = matched.values.allSatisfy { $0.bannerURL != nil }
                    if allHaveBanner {
                        break
                    }
                }
            }
        }

        return matched
    }
}
