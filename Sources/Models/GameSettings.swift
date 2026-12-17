import Foundation

struct GameSetting: Codable, Identifiable, Equatable {
    struct RenderBase: Codable, Equatable {
        let docked: [Int]
        let handheld: [Int]
    }

    let env: String
    let kind: String
    let label: String
    let note: String
    let def: String
    let section: String?
    let needs: String?
    let level: String?
    let base: RenderBase?
    let options: [[String]]?
    let min: Double?
    let max: Double?
    let step: Double?
    let on: String?
    let off: String?

    var id: String {
        env
    }

    var sectionTitle: String {
        section ?? "Game"
    }

    var isBasic: Bool {
        level == "basic"
    }

    var onValue: String {
        on ?? "1"
    }

    var offValue: String {
        off ?? "0"
    }

    enum CodingKeys: String, CodingKey {
        case env, kind, label, note
        case def = "default"
        case section, needs, level, base, options, min, max, step, on, off
    }

    func isDefault(_ value: String) -> Bool {
        if kind == "range" {
            guard let lhs = Double(value), let rhs = Double(def) else { return false }
            return abs(lhs - rhs) < 1e-6
        }
        return value == def
    }

    func accepts(_ value: String) -> Bool {
        switch kind {
        case "choice":
            return options?.contains { $0.first == value } ?? false
        case "range":
            guard !value.contains(where: { $0 == "x" || $0 == "X" }),
                  let number = Double(value), number.isFinite,
                  let lo = min, let hi = max
            else {
                return false
            }
            return number >= lo && number <= hi
        case "toggle":
            return value == onValue || value == offValue
        default:
            return true
        }
    }

    func displayLabel(for rawValue: String, handheld: Bool) -> String {
        switch kind {
        case "choice":
            if let match = options?.first(where: { $0.first == rawValue }), match.count >= 2 {
                return match[1]
            }
            return rawValue
        case "range":
            guard let numeric = Double(rawValue) else { return rawValue }
            return Self.rangeLabel(base: base, value: numeric, handheld: handheld)
        case "toggle":
            return rawValue == onValue ? "On" : "Off"
        default:
            return rawValue
        }
    }

    func formattedRangeValue(_ numeric: Double) -> String {
        let clamped: Double = if let lo = min, let hi = max {
            Swift.min(hi, Swift.max(lo, numeric))
        } else {
            numeric
        }
        let stepVal = step ?? 0.05
        let decimals = Self.decimalPlaces(for: stepVal)
        return String(format: "%.\(decimals)f", clamped)
    }

    private static func decimalPlaces(for step: Double) -> Int {
        guard step > 0, step < 1 else { return 1 }
        var scaled = step
        var places = 0
        while places < 4, abs(scaled - scaled.rounded()) > 1e-4 {
            scaled *= 10
            places += 1
        }
        return Swift.max(1, places)
    }

    static func rangeLabel(base: RenderBase?, value: Double, handheld: Bool) -> String {
        let pct = "\(Int((value * 100).rounded()))%"
        guard let base else { return pct }
        let size = handheld ? base.handheld : base.docked
        guard size.count == 2 else { return pct }
        let width = Int((Double(size[0]) * value).rounded())
        let height = Int((Double(size[1]) * value).rounded())
        return "\(width) × \(height) (\(pct))"
    }
}

struct GameSettingsFile: Codable {
    let settings: [GameSetting]
}

enum EnvOverrideSource: String, Equatable {
    case player = "Application Support"
    case bundle = "App Bundle"
}

struct EnvOverrideEntry: Equatable {
    let key: String
    let value: String
    let source: EnvOverrideSource
}

struct EnvFileData: Equatable {
    let values: [String: String]
    let entries: [EnvOverrideEntry]
    let playerEnvURL: URL?
    let bundleEnvURL: URL?

    static let empty = EnvFileData(values: [:], entries: [], playerEnvURL: nil, bundleEnvURL: nil)

    static func parse(_ content: String) -> [(key: String, value: String)] {
        var parsed: [(key: String, value: String)] = []
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#"), let eqIndex = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIndex]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: eqIndex)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            parsed.append((key: key, value: value))
        }
        return parsed
    }
}

struct LoadedGameOptions {
    let game: GameEntry
    let version: String?
    let settings: [GameSetting]
    let hasManifest: Bool
    let envData: EnvFileData
}
