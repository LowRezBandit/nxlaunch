import Foundation
@testable import nxLaunchCore
import Testing

@Suite("Metadata")
struct MetadataTests {
    @Test("Filters TitleDB JSON for only requested Title IDs")
    func filterTitleDBData() throws {
        let json = """
        {
            "70010000000025": {
                "id": "01007ef00011e000",
                "name": "The Legend of Zelda: Breath of the Wild",
                "publisher": "Nintendo",
                "releaseDate": 20170303,
                "category": ["Action", "Adventure"],
                "numberOfPlayers": 1,
                "rating": 10,
                "ratingContent": ["Fantasy Violence", "Mild Suggestive Themes"],
                "description": "Step into a world of discovery.",
                "bannerUrl": "https://img.example.com/botw_banner.jpg",
                "screenshots": [
                    "https://img.example.com/s1.jpg",
                    "https://img.example.com/s2.jpg"
                ]
            },
            "70010000099999": {
                "id": "0100000000009999",
                "name": "Unmatched Game",
                "publisher": "Other"
            }
        }
        """
        let data = try #require(json.data(using: .utf8))
        let matched = GameMetadata.filterTitleDBData(data, matching: ["01007EF00011E000"])

        #expect(matched.count == 1)
        let botw = try #require(matched["01007EF00011E000"])
        #expect(botw.schemaVersion == GameMetadata.currentSchemaVersion)
        #expect(botw.name == "The Legend of Zelda: Breath of the Wild")
        #expect(botw.publisher == "Nintendo")
        #expect(botw.releaseYear == "2017")
        #expect(botw.categories == ["Action", "Adventure"])
        #expect(botw.numberOfPlayers == 1)
        #expect(botw.minimumAge == 10)
        #expect(botw.ageRatingCode == "E10+")
        #expect(botw.ageRatingDescriptors == ["Fantasy Violence", "Mild Suggestive Themes"])
        #expect(botw.bannerURL?.absoluteString == "https://img.example.com/botw_banner.jpg")
        #expect(botw.screenshotURLs.count == 2)
        #expect(botw.summaryLine == "Nintendo  ·  2017  ·  Action · Adventure  ·  1 Player  ·  Everyone 10+")
    }

    @Test("Parses Switch 2 Nintendo eShop HTML metadata, banner, and screenshots")
    func parseNintendoStoreHTML() throws {
        let html = """
        <!DOCTYPE html><html lang="en-US"><head>
        <meta property="og:title" name="twitter:title" content="Mario Kart World – Nintendo Switch 2 Exclusive - Nintendo Official Site"/>
        <meta property="og:description" name="twitter:description" content="Race across the globe &amp; enjoy fast-paced racing with friends."/>
        <meta property="og:image" name="twitter:image" content="https://assets.nintendo.com/image/upload/c_fill,w_1200/q_auto/f_auto/dpr_2.0/store/software/switch2/70010000095431/banner123"/>
        <link rel="preload" href="https://assets.nintendo.com/image/upload/ar_16:9,c_lpad,w_1240/f_auto/q_auto/store/software/switch2/70010000095431/banner123" as="image"/>
        <img src="https://assets.nintendo.com/image/upload/ar_16:9,w_656/f_auto/q_auto/store/software/switch2/70010000095431/screenA"/>
        <img src="https://assets.nintendo.com/image/upload/ar_16:9,w_1240/f_auto/q_auto/store/software/switch2/70010000095431/screenA"/>
        <img src="https://assets.nintendo.com/image/upload/ar_16:9,w_656/f_auto/q_auto/store/software/switch2/70010000095431/screenB"/>
        <script id="__NEXT_DATA__" type="application/json">
        {
          "props": {
            "pageProps": {
              "linkedData": [
                {
                  "publisher": {"name": "Nintendo"},
                  "numberOfPlayers": {"minValue": 1, "maxValue": 4}
                }
              ],
              "initialApolloState": {
                "Product:{\\\"sku\\\":\\\"7100999999\\\"}": {
                  "applicationId": "0100999999999999",
                  "softwarePublisher": "Yacht Club Games",
                  "releaseDateDisplay": "06/01/2021"
                },
                "Product:{\\\"sku\\\":\\\"7100122824\\\"}": {
                  "applicationId": "0400C3F00006E000",
                  "nsuid": "70010000095431",
                  "softwarePublisher": "Nintendo",
                  "releaseDateDisplay": "06/05/2025",
                  "tags": {"genres": [{"label": "Racing"}, {"label": "Multiplayer"}]},
                  "playerCount": "1 - 4",
                  "esrbRating": {"code": "E", "label": "Everyone"},
                  "esrbDescriptors": [{"label": "Mild Cartoon Violence"}, {"label": "mild cartoon violence"}],
                  "interactiveElements": ["In-Game Purchases"],
                  "productGallery": [
                    {"resourceType": "video", "publicId": "store/software/switch2/70010000095431/Video/clip1"},
                    {"resourceType": "image", "publicId": "store/software/switch2/70010000095431/screenA"},
                    {"resourceType": "image", "publicId": "store/software/switch2/70010000095431/screenB"}
                  ]
                }
              }
            }
          }
        }
        </script>
        </head><body></body></html>
        """

        let meta = try #require(GameMetadata.fromNintendoStoreHTML(html, titleID: "0400c3f00006e000"))
        #expect(meta.schemaVersion == GameMetadata.currentSchemaVersion)
        #expect(meta.titleID == "0400C3F00006E000")
        #expect(meta.name == "Mario Kart World")
        #expect(meta.description == "Race across the globe & enjoy fast-paced racing with friends.")
        #expect(meta.bannerURL?.absoluteString == "https://assets.nintendo.com/image/upload/c_fill,w_1200/q_auto/f_jpg/dpr_2.0/store/software/switch2/70010000095431/banner123")
        #expect(meta.screenshotURLs.count == 2)
        #expect(meta.screenshotURLs[0].absoluteString == "https://assets.nintendo.com/image/upload/c_fill,w_1920/q_auto/f_jpg/store/software/switch2/70010000095431/screenA")
        #expect(meta.screenshotURLs[1].absoluteString == "https://assets.nintendo.com/image/upload/c_fill,w_1920/q_auto/f_jpg/store/software/switch2/70010000095431/screenB")
        #expect(meta.summaryLine == "Nintendo  ·  2025  ·  Racing · Multiplayer  ·  1–4 Players  ·  Everyone")
        #expect(meta.metadataChips == ["Nintendo", "2025", "Racing · Multiplayer", "1–4 Players", "Everyone"])
        #expect(meta.minimumAge == 0)
        #expect(meta.ageRatingCode == "E")
        #expect(meta.ageRatingDescriptors == ["Mild Cartoon Violence", "In-Game Purchases"])
    }

    @Test("Falls back to linkedData contentRating when Apollo product omits esrbRating")
    func parseLinkedDataContentRating() throws {
        let html = """
        <!DOCTYPE html><html><head>
        <meta property="og:title" content="Metroid Prime 4"/>
        <script id="__NEXT_DATA__" type="application/json">
        {
          "props": {
            "pageProps": {
              "linkedData": [
                {
                  "publisher": {"name": "Nintendo"},
                  "contentRating": "ESRB T"
                }
              ],
              "initialApolloState": {
                "Product:1": {
                  "applicationId": "0100000000001234"
                }
              }
            }
          }
        }
        </script>
        </head><body></body></html>
        """

        let meta = try #require(GameMetadata.fromNintendoStoreHTML(html, titleID: "0100000000001234"))
        #expect(meta.ageRatingCode == "T")
        #expect(meta.minimumAge == 13)
        #expect(meta.ageRatingDescriptors.isEmpty)
    }

    @Test("Normalizes ESRB codes, aliases, and TitleDB integer ratings")
    func normalizeAgeRatings() {
        #expect(AgeRatingNormalizer.normalize(code: "E") == NormalizedAgeRating(code: "E", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "Everyone") == NormalizedAgeRating(code: "E", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "ESRB E10+") == NormalizedAgeRating(code: "E10+", minimumAge: 10))
        #expect(AgeRatingNormalizer.normalize(code: "Teen") == NormalizedAgeRating(code: "T", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalize(code: "Mature 17+") == NormalizedAgeRating(code: "M", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalize(code: "Adults Only 18+") == NormalizedAgeRating(code: "AO", minimumAge: 18))
        #expect(AgeRatingNormalizer.normalize(code: "RP") == NormalizedAgeRating(code: "RP", minimumAge: nil))
        #expect(AgeRatingNormalizer.normalize(code: "Rating Pending") == NormalizedAgeRating(code: "RP", minimumAge: nil))
        #expect(AgeRatingNormalizer.normalize(code: "PEGI 12") == NormalizedAgeRating(code: "PEGI 12", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalize(code: "  ") == NormalizedAgeRating(code: nil, minimumAge: nil))

        #expect(AgeRatingNormalizer.normalizeTitleDBRating(0) == NormalizedAgeRating(code: "E", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(6) == NormalizedAgeRating(code: "E", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(10) == NormalizedAgeRating(code: "E10+", minimumAge: 10))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(13) == NormalizedAgeRating(code: "T", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(17) == NormalizedAgeRating(code: "M", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(18) == NormalizedAgeRating(code: "AO", minimumAge: 18))
        #expect(AgeRatingNormalizer.normalizeTitleDBRating(nil) == NormalizedAgeRating(code: nil, minimumAge: nil))
    }

    @Test("Decodes legacy schema v6 GameMetadata JSON without rating fields")
    func decodesLegacyMetadataWithoutRatingFields() throws {
        let json = """
        {
            "schemaVersion": 6,
            "titleID": "0100000000000001",
            "name": "Legacy Game",
            "categories": ["Action"],
            "screenshotURLs": [],
            "fetchedAt": 0
        }
        """
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(GameMetadata.self, from: data)
        #expect(decoded.schemaVersion == 6)
        #expect(decoded.minimumAge == nil)
        #expect(decoded.ageRatingCode == nil)
        #expect(decoded.ageRatingDescriptors.isEmpty)
    }

    @Test("Normalizes multiline descriptions into clean paragraphs")
    func cleanDescriptionNormalization() {
        let meta = GameMetadata(
            titleID: "0100000000000001",
            name: "Test",
            publisher: nil,
            description: "First line.\n\nSecond line.\nThird line.",
            bannerURL: nil,
            screenshotURLs: [],
            fetchedAt: Date()
        )
        #expect(meta.cleanDescription == "First line.\nSecond line.\nThird line.")
    }

    @Test("Parses Japanese store-jp.nintendo.com metadata, full description, CERO rating, and screenshots")
    func parseJapaneseStoreHTML() throws {
        let html = """
        <!DOCTYPE html><html lang="ja"><head>
        <meta property="og:title" content="バテン・カイトス I &amp; II HD Remaster"/>
        <meta property="og:description" content="任天堂の公式オンラインストア。ダウンロード版の販売ページ。"/>
        <meta property="og:image" content="https://store-jp.nintendo.com/on/demandware.static/-/Sites-all-master-catalog/ja_JP/dw03/products/D70010000055733/heroBanner/hero.jpg"/>
        </head><body>
        <div>キャンセル</div>
        <div class="mt-8 break-words"><div class="text-base">当時のグラフィックをHDリマスター<br>バトル中の背景データ、UIの一部を描き直しHD化。<br><br>遊びやすくなりました！</div></div>
        <div class="mt-16"><p>※メーカーによる説明です。</p></div>
        <div data-testid="ProductDetail_ScreenShotListBlock">
        <img src="https://store-jp.nintendo.com/on/demandware.static/-/Sites-all-master-catalog/ja_JP/dw08/products/D70010000055733/screenShot/s1.jpg"/>
        <img src="https://store-jp.nintendo.com/on/demandware.static/-/Sites-all-master-catalog/ja_JP/dw08/products/D70010000055733/screenShot/s1.jpg"/>
        <img src="https://store-jp.nintendo.com/on/demandware.static/-/Sites-all-master-catalog/ja_JP/dw12/products/D70010000055733/screenShot/s2.jpg"/>
        </div>
        <a href="/list/tag/0005?page=1">ロールプレイング</a>
        <img src="https://store-jp.nintendo.com/on/demandware.static/-/Sites-all-master-catalog/ja_JP/dw1d/ratings/CERO/rating/2.svg" alt="CERO B"/>
        <table>
        <tr><th scope="row">プレイ人数</th><td>1人</td></tr>
        <tr><th scope="row">メーカー</th><td>バンダイナムコエンターテインメント</td></tr>
        </table>
        <script>{"validFrom":{"default":"2023-07-12T15:00:00.000Z"}}</script>
        </body></html>
        """

        let meta = try #require(GameMetadata.fromNintendoStoreHTML(html, titleID: "0100f28018ca4000"))
        #expect(meta.schemaVersion == GameMetadata.currentSchemaVersion)
        #expect(meta.titleID == "0100F28018CA4000")
        #expect(meta.name == "バテン・カイトス I & II HD Remaster")
        #expect(meta.publisher == "バンダイナムコエンターテインメント")
        #expect(meta.releaseYear == "2023")
        #expect(meta.categories == ["ロールプレイング"])
        #expect(meta.numberOfPlayers == 1)
        #expect(meta.ageRatingCode == "CERO B")
        #expect(meta.minimumAge == 13)
        #expect(meta.metadataChips == [
            "バンダイナムコエンターテインメント",
            "2023",
            "ロールプレイング",
            "1 Player",
            "CERO B (12+)",
        ])
        #expect(meta.description == "当時のグラフィックをHDリマスター\nバトル中の背景データ、UIの一部を描き直しHD化。\n\n遊びやすくなりました！")
        #expect(meta.screenshotURLs.count == 2)
    }

    @Test("Normalizes non-US regional age ratings (CERO, PEGI, USK) to ESRB age buckets")
    func normalizesRegionalAgeRatings() {
        #expect(AgeRatingNormalizer.normalize(code: "CERO A") == NormalizedAgeRating(code: "CERO A", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "CERO B") == NormalizedAgeRating(code: "CERO B", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalize(code: "CERO C") == NormalizedAgeRating(code: "CERO C", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalize(code: "CERO D") == NormalizedAgeRating(code: "CERO D", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalize(code: "CERO Z") == NormalizedAgeRating(code: "CERO Z", minimumAge: 18))

        #expect(AgeRatingNormalizer.normalize(code: "PEGI 3") == NormalizedAgeRating(code: "PEGI 3", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "PEGI 7") == NormalizedAgeRating(code: "PEGI 7", minimumAge: 10))
        #expect(AgeRatingNormalizer.normalize(code: "PEGI 12") == NormalizedAgeRating(code: "PEGI 12", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalize(code: "PEGI 16") == NormalizedAgeRating(code: "PEGI 16", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalize(code: "PEGI 18") == NormalizedAgeRating(code: "PEGI 18", minimumAge: 18))

        #expect(AgeRatingNormalizer.normalize(code: "USK 0") == NormalizedAgeRating(code: "USK 0", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "USK 6") == NormalizedAgeRating(code: "USK 6", minimumAge: 0))
        #expect(AgeRatingNormalizer.normalize(code: "USK 12") == NormalizedAgeRating(code: "USK 12", minimumAge: 13))
        #expect(AgeRatingNormalizer.normalize(code: "USK 16") == NormalizedAgeRating(code: "USK 16", minimumAge: 17))
        #expect(AgeRatingNormalizer.normalize(code: "USK 18") == NormalizedAgeRating(code: "USK 18", minimumAge: 18))
    }

    @Test("LauncherConfig decodes online_metadata_enabled with default true")
    func configOnlineMetadataDecoding() throws {
        let legacyData = Data("{}".utf8)
        let legacy = try JSONDecoder().decode(LauncherConfig.self, from: legacyData)
        #expect(legacy.onlineMetadataEnabled == true)

        let disabledData = Data(#"{"online_metadata_enabled": false}"#.utf8)
        let disabled = try JSONDecoder().decode(LauncherConfig.self, from: disabledData)
        #expect(disabled.onlineMetadataEnabled == false)
    }
}
