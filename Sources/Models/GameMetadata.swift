import Foundation

/// Lightweight per-game metadata fetched directly from Nintendo eShop and cached locally by Title ID.
struct GameMetadata: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 7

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

    /// Extracts metadata, hero banner, and up to 3 screenshots from a Nintendo eShop product page.
    static func fromNintendoStoreHTML(_ html: String, titleID: String, fetchedAt: Date = Date()) -> GameMetadata? {
        let normalizedID = titleID.uppercased()

        let rawTitle = extractMetaContent(in: html, keys: ["og:title", "twitter:title"])
        let cleanedTitle = rawTitle.flatMap { cleanStoreTitle($0) }
        let rawDesc = extractMetaContent(in: html, keys: ["og:description", "twitter:description", "description"])
        let description = rawDesc.map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        let rawBanner = extractMetaContent(in: html, keys: ["og:image", "twitter:image"])
        let bannerURL = rawBanner.flatMap { URL(string: normalizeCloudinaryJPEG($0)) }
        let bannerAssetKey = bannerURL.flatMap { softwareAssetKey(from: $0.absoluteString) }

        let nextDetails = extractNextDataDetails(
            from: html,
            titleID: normalizedID,
            excludingAssetKey: bannerAssetKey,
            screenshotLimit: Int.max
        )
        let screenshotURLs = !nextDetails.screenshotURLs.isEmpty
            ? nextDetails.screenshotURLs
            : extractScreenshotURLs(
                from: html,
                nsuid: nextDetails.nsuid,
                excludingAssetKey: bannerAssetKey,
                limit: Int.max
            )

        let hasUsefulContent = (cleanedTitle?.isEmpty == false)
            || (description?.isEmpty == false)
            || bannerURL != nil
            || !screenshotURLs.isEmpty
        guard hasUsefulContent else { return nil }

        return GameMetadata(
            schemaVersion: currentSchemaVersion,
            titleID: normalizedID,
            name: cleanedTitle,
            publisher: nextDetails.publisher,
            releaseYearText: nextDetails.releaseYear,
            categories: nextDetails.genres,
            numberOfPlayers: nextDetails.playerCount,
            minimumAge: nextDetails.ageRating.minimumAge,
            ageRatingCode: nextDetails.ageRating.code,
            ageRatingDescriptors: nextDetails.ageRatingDescriptors,
            description: (description?.isEmpty == false) ? description : nil,
            bannerURL: bannerURL,
            screenshotURLs: screenshotURLs,
            fetchedAt: fetchedAt
        )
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

    // MARK: - HTML & JSON Extraction Helpers

    private static func extractMetaContent(in html: String, keys: [String]) -> String? {
        let nsHTML = html as NSString
        guard let tagRegex = try? NSRegularExpression(pattern: #"<meta\b[^>]*>"#, options: [.caseInsensitive]) else {
            return nil
        }
        let matches = tagRegex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))

        for key in keys {
            for match in matches {
                let tag = nsHTML.substring(with: match.range)
                let propVal = extractAttribute(named: "property", in: tag)
                let nameVal = extractAttribute(named: "name", in: tag)
                guard propVal?.caseInsensitiveCompare(key) == .orderedSame
                    || nameVal?.caseInsensitiveCompare(key) == .orderedSame
                else {
                    continue
                }
                if let content = extractAttribute(named: "content", in: tag), !content.isEmpty {
                    return decodeHTMLEntities(content)
                }
            }
        }
        return nil
    }

    private static func extractAttribute(named attr: String, in tag: String) -> String? {
        let pattern = #"\b"# + NSRegularExpression.escapedPattern(for: attr) + #"\s*=\s*"([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsTag = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: nsTag.length)),
              match.numberOfRanges > 1
        else {
            return nil
        }
        return nsTag.substring(with: match.range(at: 1))
    }

    private static func cleanStoreTitle(_ raw: String) -> String? {
        var title = decodeHTMLEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [
            " - Nintendo Official Site",
            " – Nintendo Official Site",
            " | Nintendo",
            " - Nintendo",
        ]
        for suffix in suffixes {
            if let range = title.range(of: suffix, options: [.caseInsensitive, .backwards]) {
                title = String(title[..<range.lowerBound])
            }
        }
        // Strip trailing platform callouts like " – Nintendo Switch 2 Exclusive" or " for Nintendo Switch"
        let platformTags = [
            " – Nintendo Switch 2 Exclusive",
            " - Nintendo Switch 2 Exclusive",
            " – Nintendo Switch 2",
            " - Nintendo Switch 2",
            " for Nintendo Switch 2",
            " for Nintendo Switch",
        ]
        for tag in platformTags {
            if let range = title.range(of: tag, options: [.caseInsensitive, .backwards]) {
                title = String(title[..<range.lowerBound])
            }
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    private static func extractScreenshotURLs(
        from html: String,
        nsuid: String?,
        excludingAssetKey: String?,
        limit: Int
    ) -> [URL] {
        let pattern = #"https://assets\.nintendo\.com/image/upload/[^"'\s\\<>]+/store/software/[^"'\s\\<>]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))

        var seenKeys = Set<String>()
        if let excludingAssetKey {
            seenKeys.insert(excludingAssetKey)
        }
        var results: [URL] = []

        for match in matches {
            let rawURL = nsHTML.substring(with: match.range)
            guard let key = softwareAssetKey(from: rawURL),
                  !key.contains("/Video/"),
                  !seenKeys.contains(key)
            else {
                continue
            }
            if let nsuid, !nsuid.isEmpty, !key.contains("/\(nsuid)/") {
                continue
            }
            seenKeys.insert(key)
            let normalized = "https://assets.nintendo.com/image/upload/c_fill,w_1920/q_auto/f_jpg/\(key)"
            if let url = URL(string: normalized) {
                results.append(url)
                if results.count >= limit {
                    break
                }
            }
        }
        return results
    }

    private static func softwareAssetKey(from urlString: String) -> String? {
        guard let range = urlString.range(of: "store/software/") else {
            return nil
        }
        let tail = String(urlString[range.lowerBound...])
        return tail.split(separator: "?").first.map(String.init)
    }

    private static func normalizeCloudinaryJPEG(_ urlString: String) -> String {
        urlString.replacingOccurrences(of: "/f_auto/", with: "/f_jpg/")
    }

    private struct NextDataDetails {
        var nsuid: String?
        var publisher: String?
        var releaseYear: String?
        var genres: [String] = []
        var playerCount: Int?
        var ageRating = NormalizedAgeRating(code: nil, minimumAge: nil)
        var ageRatingDescriptors: [String] = []
        var screenshotURLs: [URL] = []
    }

    private static func extractNextDataDetails(
        from html: String,
        titleID: String,
        excludingAssetKey: String?,
        screenshotLimit: Int
    ) -> NextDataDetails {
        let pattern = #"<script\b[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return NextDataDetails()
        }
        let nsHTML = html as NSString
        guard let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: nsHTML.length)),
              match.numberOfRanges > 1
        else {
            return NextDataDetails()
        }
        let jsonString = nsHTML.substring(with: match.range(at: 1))
        guard let data = jsonString.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = root["props"] as? [String: Any],
              let pageProps = props["pageProps"] as? [String: Any]
        else {
            return NextDataDetails()
        }

        var details = NextDataDetails()
        var seenScreenshotKeys = Set<String>()
        if let excludingAssetKey {
            seenScreenshotKeys.insert(excludingAssetKey)
        }

        // 1. Find the exact product in initialApolloState matching `applicationId == titleID`.
        if let apollo = pageProps["initialApolloState"] as? [String: Any] {
            let matchedProduct = apollo.values.compactMap { $0 as? [String: Any] }.first { dict in
                (dict["applicationId"] as? String)?.uppercased() == titleID
            }
            if let product = matchedProduct {
                details.nsuid = product["nsuid"] as? String
                if let pub = (product["softwarePublisher"] as? String) ?? (product["publisherName"] as? String),
                   !pub.isEmpty
                {
                    details.publisher = pub
                }
                if let rel = (product["releaseDateDisplay"] as? String) ?? (product["releaseDate"] as? String),
                   let year = rel.split(whereSeparator: { !$0.isNumber }).first(where: { $0.count == 4 })
                {
                    details.releaseYear = String(year)
                }
                if let tags = product["tags"] as? [String: Any],
                   let genreTags = tags["genres"] as? [[String: Any]]
                {
                    details.genres = genreTags.compactMap { $0["label"] as? String }.filter { !$0.isEmpty }
                } else if let genres = product["genres"] as? [String], !genres.isEmpty {
                    details.genres = genres
                }
                if let players = product["playerCount"] as? String {
                    let digits = players.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                    details.playerCount = digits.max()
                }
                details.ageRating = extractESRBFromApolloProduct(product)
                details.ageRatingDescriptors = extractDescriptorsFromApolloProduct(product)
                if let gallery = product["productGallery"] as? [[String: Any]] {
                    for item in gallery {
                        guard (item["resourceType"] as? String) == "image",
                              let publicId = item["publicId"] as? String,
                              !publicId.contains("/Video/"),
                              let key = softwareAssetKey(from: publicId),
                              !seenScreenshotKeys.contains(key)
                        else {
                            continue
                        }
                        seenScreenshotKeys.insert(key)
                        if let url = URL(string: "https://assets.nintendo.com/image/upload/c_fill,w_1920/q_auto/f_jpg/\(key)") {
                            details.screenshotURLs.append(url)
                            if details.screenshotURLs.count >= screenshotLimit {
                                break
                            }
                        }
                    }
                }
            }
        }

        // 2. Supplement from linkedData (VideoGame + ImageObject gallery entries).
        if let linkedData = pageProps["linkedData"] as? [Any] {
            if let gameLD = linkedData.first as? [String: Any] {
                if details.publisher == nil,
                   let pubObj = gameLD["publisher"] as? [String: Any],
                   let pubName = pubObj["name"] as? String,
                   !pubName.isEmpty
                {
                    details.publisher = pubName
                }
                if details.playerCount == nil,
                   let numPlayers = gameLD["numberOfPlayers"] as? [String: Any]
                {
                    details.playerCount = (numPlayers["maxValue"] as? Int) ?? (numPlayers["minValue"] as? Int)
                }
                if details.ageRating.code == nil,
                   let contentRating = gameLD["contentRating"] as? String
                {
                    details.ageRating = AgeRatingNormalizer.normalize(code: contentRating)
                }
            }
            if details.screenshotURLs.count < screenshotLimit, linkedData.count > 1,
               let galleryLD = linkedData[1] as? [[String: Any]]
            {
                for item in galleryLD {
                    guard (item["@type"] as? String) == "ImageObject",
                          let contentURL = item["contentUrl"] as? String,
                          !contentURL.contains("/Video/"),
                          let key = softwareAssetKey(from: contentURL),
                          !seenScreenshotKeys.contains(key)
                    else {
                        continue
                    }
                    seenScreenshotKeys.insert(key)
                    if let url = URL(string: "https://assets.nintendo.com/image/upload/c_fill,w_1920/q_auto/f_jpg/\(key)") {
                        details.screenshotURLs.append(url)
                        if details.screenshotURLs.count >= screenshotLimit {
                            break
                        }
                    }
                }
            }
        }

        return details
    }

    private static func extractESRBFromApolloProduct(_ product: [String: Any]) -> NormalizedAgeRating {
        if let esrbDict = product["esrbRating"] as? [String: Any] {
            let rawCode = (esrbDict["code"] as? String)
                ?? (esrbDict["label"] as? String)
                ?? (esrbDict["name"] as? String)
                ?? (esrbDict["shortDescription"] as? String)
                ?? (esrbDict["rating"] as? String)
            return AgeRatingNormalizer.normalize(code: rawCode)
        }
        if let esrbString = (product["esrbRating"] as? String) ?? (product["contentRating"] as? String) {
            return AgeRatingNormalizer.normalize(code: esrbString)
        }
        if let ageInt = product["rating"] as? Int {
            return AgeRatingNormalizer.normalizeTitleDBRating(ageInt)
        }
        return NormalizedAgeRating(code: nil, minimumAge: nil)
    }

    private static func extractDescriptorsFromApolloProduct(_ product: [String: Any]) -> [String] {
        var rawDescriptors: [String] = []
        let candidateKeys = ["esrbDescriptors", "interactiveElements", "ratingDescriptors"]
        for key in candidateKeys {
            rawDescriptors.append(contentsOf: extractStringLabels(from: product[key]))
        }
        if let esrbDict = product["esrbRating"] as? [String: Any] {
            rawDescriptors.append(contentsOf: extractStringLabels(from: esrbDict["descriptors"]))
        }
        return AgeRatingNormalizer.normalizeDescriptors(rawDescriptors)
    }

    private static func extractStringLabels(from value: Any?) -> [String] {
        if let strings = value as? [String] {
            return strings
        }
        if let objects = value as? [[String: Any]] {
            return objects.compactMap { obj in
                (obj["label"] as? String) ?? (obj["name"] as? String) ?? (obj["description"] as? String)
            }
        }
        return []
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        var result = text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")

        if let hexRegex = try? NSRegularExpression(pattern: #"&#x([0-9a-fA-F]+);"#) {
            let ns = result as NSString
            let matches = hexRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let hex = ns.substring(with: match.range(at: 1))
                if let code = UInt32(hex, radix: 16), let scalar = UnicodeScalar(code) {
                    result = (result as NSString).replacingCharacters(in: match.range, with: String(scalar))
                }
            }
        }
        return result
    }
}
