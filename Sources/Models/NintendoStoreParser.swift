import Foundation

/// Parses product metadata, banners, descriptions, and screenshots from Nintendo eShop HTML
/// (supporting both US/GB Next.js pages and JP `store-jp.nintendo.com` pages).
enum NintendoStoreParser {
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

    private struct JPStoreDetails {
        var publisher: String?
        var releaseYear: String?
        var genres: [String] = []
        var playerCount: Int?
        var ageRating = NormalizedAgeRating(code: nil, minimumAge: nil)
        var description: String?
        var screenshotURLs: [URL] = []
    }

    /// Extracts metadata, hero banner, and screenshots from a Nintendo eShop product page.
    static func parse(_ html: String, titleID: String, fetchedAt: Date = Date()) -> GameMetadata? {
        let normalizedID = titleID.uppercased()

        let rawTitle = extractMetaContent(in: html, keys: ["og:title", "twitter:title"])
        let cleanedTitle = rawTitle.flatMap { cleanStoreTitle($0) }
        let rawDesc = extractMetaContent(in: html, keys: ["og:description", "twitter:description", "description"])
        let metaDescription = rawDesc.map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        let rawBanner = extractMetaContent(in: html, keys: ["og:image", "twitter:image"])
        let bannerURL = rawBanner.flatMap { URL(string: normalizeCloudinaryJPEG($0)) }
        let bannerAssetKey = bannerURL.flatMap { softwareAssetKey(from: $0.absoluteString) }

        let nextDetails = extractNextDataDetails(
            from: html,
            titleID: normalizedID,
            excludingAssetKey: bannerAssetKey,
            screenshotLimit: Int.max
        )
        let hasNextData = nextDetails.nsuid != nil
            || nextDetails.publisher != nil
            || nextDetails.releaseYear != nil
            || !nextDetails.genres.isEmpty
            || !nextDetails.screenshotURLs.isEmpty

        let jpDetails = (!hasNextData && isJPStoreHTML(html))
            ? extractJPStoreDetails(from: html)
            : nil

        let description = (jpDetails?.description?.isEmpty == false) ? jpDetails?.description : metaDescription
        let screenshotURLs: [URL] = if !nextDetails.screenshotURLs.isEmpty {
            nextDetails.screenshotURLs
        } else if let jpScreens = jpDetails?.screenshotURLs, !jpScreens.isEmpty {
            jpScreens
        } else {
            extractScreenshotURLs(
                from: html,
                nsuid: nextDetails.nsuid,
                excludingAssetKey: bannerAssetKey,
                limit: Int.max
            )
        }

        let publisher = nextDetails.publisher ?? jpDetails?.publisher
        let releaseYearText = nextDetails.releaseYear ?? jpDetails?.releaseYear
        let categories = !nextDetails.genres.isEmpty ? nextDetails.genres : (jpDetails?.genres ?? [])
        let playerCount = nextDetails.playerCount ?? jpDetails?.playerCount
        let ageRating = nextDetails.ageRating.code != nil ? nextDetails.ageRating : (jpDetails?.ageRating ?? nextDetails.ageRating)

        let hasUsefulContent = (cleanedTitle?.isEmpty == false)
            || (description?.isEmpty == false)
            || bannerURL != nil
            || !screenshotURLs.isEmpty
        guard hasUsefulContent else { return nil }

        return GameMetadata(
            schemaVersion: GameMetadata.currentSchemaVersion,
            titleID: normalizedID,
            name: cleanedTitle,
            publisher: publisher,
            releaseYearText: releaseYearText,
            categories: categories,
            numberOfPlayers: playerCount,
            minimumAge: ageRating.minimumAge,
            ageRatingCode: ageRating.code,
            ageRatingDescriptors: nextDetails.ageRatingDescriptors,
            description: (description?.isEmpty == false) ? description : nil,
            bannerURL: bannerURL,
            screenshotURLs: screenshotURLs,
            fetchedAt: fetchedAt
        )
    }

    // MARK: - US / GB Next.js Store Extraction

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

    // MARK: - JP Store Extraction (`store-jp.nintendo.com`)

    private static func isJPStoreHTML(_ html: String) -> Bool {
        html.contains("store-jp.nintendo.com") || html.contains("※メーカーによる説明です。")
    }

    private static func extractJPStoreDetails(from html: String) -> JPStoreDetails {
        var details = JPStoreDetails()
        details.publisher = extractJPTableValue(label: "メーカー", in: html)

        if let playersText = extractJPTableValue(label: "プレイ人数", in: html) {
            let digits = playersText.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            details.playerCount = digits.max()
        }

        details.releaseYear = firstCapture(
            pattern: #""validFrom"\s*:\s*\{\s*"default"\s*:\s*"(\d{4})-\d{2}-\d{2}"#,
            in: html
        )
        details.genres = extractJPGenres(in: html)

        if let rawCERO = firstCapture(pattern: #"alt="(CERO\s+[A-Z])""#, in: html, options: [.caseInsensitive]) {
            details.ageRating = AgeRatingNormalizer.normalize(code: rawCERO)
        }

        details.description = extractJPDescription(in: html)
        details.screenshotURLs = extractJPScreenshots(in: html)
        return details
    }

    private static func extractJPTableValue(label: String, in html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: label)
        let pattern = #"<th\b[^>]*>\s*"# + escaped + #"\s*</th>\s*<td\b[^>]*>(.*?)</td>"#
        guard let raw = firstCapture(pattern: pattern, in: html, options: [.dotMatchesLineSeparators]) else {
            return nil
        }
        let cleaned = stripHTML(raw)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func extractJPGenres(in html: String) -> [String] {
        let pattern = #"<a\b[^>]*href="/list/tag/[^"]*"[^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var seen = Set<String>()
        var result: [String] = []
        for match in matches where match.numberOfRanges > 1 {
            let genre = stripHTML(nsHTML.substring(with: match.range(at: 1)))
            guard !genre.isEmpty, seen.insert(genre).inserted else { continue }
            result.append(genre)
        }
        return result
    }

    private static func extractJPDescription(in html: String) -> String? {
        guard let markerRange = html.range(of: "※メーカーによる説明です。") else {
            return nil
        }
        let beforeMarker = html[..<markerRange.lowerBound]
        guard let lastCloseRange = beforeMarker.range(of: "</div>", options: .backwards) else {
            return nil
        }
        let beforeLastClose = beforeMarker[..<lastCloseRange.lowerBound]
        guard let openDivStart = beforeLastClose.range(of: "<div", options: .backwards),
              let openDivEnd = beforeLastClose[openDivStart.lowerBound...].range(of: ">")
        else {
            return nil
        }
        let contentStart = openDivEnd.upperBound
        let contentSlice: Substring = if let innerClose = beforeMarker[contentStart...].range(of: "</div>") {
            beforeMarker[contentStart ..< innerClose.lowerBound]
        } else {
            beforeMarker[contentStart ..< lastCloseRange.lowerBound]
        }
        let withNewlines = String(contentSlice).replacingOccurrences(
            of: #"<br\s*/?>"#,
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        let cleaned = stripHTML(withNewlines, preserveNewlines: true)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func extractJPScreenshots(in html: String) -> [URL] {
        let pattern = #"https://store-jp\.nintendo\.com/on/demandware\.static/[^"'\s\\<>]+/products/[^"'\s\\<>]+/screenShot/[^"'\s\\<>]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var seen = Set<String>()
        var results: [URL] = []
        for match in matches {
            let raw = decodeHTMLEntities(nsHTML.substring(with: match.range))
            guard seen.insert(raw).inserted, let url = URL(string: raw) else { continue }
            results.append(url)
        }
        return results
    }

    // MARK: - Shared HTML & URL Helpers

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

    private static func firstCapture(
        pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return nil
        }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)),
              match.numberOfRanges > 1
        else {
            return nil
        }
        return nsText.substring(with: match.range(at: 1))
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

    private static func stripHTML(_ raw: String, preserveNewlines: Bool = false) -> String {
        let stripped = raw.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let decoded = decodeHTMLEntities(stripped)
        if !preserveNewlines {
            return decoded
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
        }
        let lines = decoded
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var collapsed: [String] = []
        var blankRun = 0
        for line in lines {
            if line.isEmpty {
                blankRun += 1
                if blankRun == 1, !collapsed.isEmpty {
                    collapsed.append("")
                }
            } else {
                blankRun = 0
                collapsed.append(line)
            }
        }
        while collapsed.last?.isEmpty == true {
            collapsed.removeLast()
        }
        return collapsed.joined(separator: "\n")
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
