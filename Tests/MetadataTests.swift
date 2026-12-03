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
        #expect(botw.bannerURL?.absoluteString == "https://img.example.com/botw_banner.jpg")
        #expect(botw.screenshotURLs.count == 2)
        #expect(botw.summaryLine == "Nintendo  ·  2017  ·  Action · Adventure  ·  1 Player")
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
        #expect(meta.summaryLine == "Nintendo  ·  2025  ·  Racing · Multiplayer  ·  1–4 Players")
        #expect(meta.metadataChips == ["Nintendo", "2025", "Racing · Multiplayer", "1–4 Players"])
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

    @Test("LauncherConfig decodes online_metadata_enabled with default true")
    func configOnlineMetadataDecoding() throws {
        let legacyData = try #require("{}".data(using: .utf8))
        let legacy = try JSONDecoder().decode(LauncherConfig.self, from: legacyData)
        #expect(legacy.onlineMetadataEnabled == true)

        let disabledData = try #require(#"{"online_metadata_enabled": false}"#.data(using: .utf8))
        let disabled = try JSONDecoder().decode(LauncherConfig.self, from: disabledData)
        #expect(disabled.onlineMetadataEnabled == false)
    }
}
