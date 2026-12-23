import Foundation

/// Text stored in the camera and copied into photos (owner, artist, copyright).
public struct TextSetting: Codable, Equatable, Sendable {
    public let name: String
    public let value: String
    public let writable: Bool
    public init(name: String, value: String, writable: Bool) {
        self.name = name; self.value = value; self.writable = writable
    }

    /// Known gphoto2 settings. The lengths are meant for Canon EOS bodies; reading the values
    /// back reveals a camera that truncates earlier.
    public static let known: [(name: String, label: String, maxLength: Int)] = [
        ("ownername", "Propriétaire", 31), ("artist", "Auteur", 63), ("copyright", "Copyright", 63),
    ]

    public var label: String { Self.label(name) }
    public static func label(_ name: String) -> String { known.first { $0.name == name }?.label ?? name }

    /// Cameras only accept ASCII: strip accents and reject anything else rather than write
    /// unreadable text into photos.
    public static func prepare(_ text: String, for name: String) throws -> String {
        guard let setting = known.first(where: { $0.name == name }) else {
            throw CameraError(.unsupported, "Réglage inconnu : \(name).")
        }
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (from, to) in [("©", "(c)"), ("œ", "oe"), ("Œ", "OE"), ("æ", "ae"), ("Æ", "AE"), ("’", "'"), ("\u{a0}", " ")] {
            result = result.replacingOccurrences(of: from, with: to)
        }
        result = result.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        guard result.unicodeScalars.allSatisfy({ (0x20...0x7e).contains($0.value) }) else {
            throw CameraError(.other, "\(setting.label) : utilisez seulement des lettres latines, des chiffres et la ponctuation courante.")
        }
        guard result.count <= setting.maxLength else {
            throw CameraError(.other, "\(setting.label) : \(setting.maxLength) caractères au maximum (\(result.count) saisis).")
        }
        return result
    }
}
