import UIKit
import CoreText

/**
 * Symbole wie in der SwiftUI-Fassung: ab iOS 13 die echten SF-Symbole, auf iOS 12 die passenden
 * Material-Icons (Schriften in `Resources/Fonts`, Zuordnung in [IconMap]).
 */
enum Icon {
    private static var cache: [String: UIImage] = [:]
    private static var fontNames: (regular: String?, outlined: String?)?

    /** Vorlagenbild (färbt sich nach `tintColor`), Kantenlänge etwa `size` Punkte. */
    static func image(_ name: String, size: CGFloat = 17, weight: UIFont.Weight = .regular) -> UIImage {
        let key = "\(name)|\(size)|\(weight.rawValue)"
        if let cached = cache[key] { return cached }
        let image = render(name, size: size, weight: weight).withRenderingMode(.alwaysTemplate)
        cache[key] = image
        return image
    }

    /** Fest eingefärbtes Bild (z.B. für Kartensymbole). */
    static func image(_ name: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor) -> UIImage {
        let template = image(name, size: size, weight: weight)
        return UIGraphicsImageRenderer(size: template.size).image { _ in
            color.setFill()
            let rect = CGRect(origin: .zero, size: template.size)
            template.draw(in: rect)
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }
    }

    static func exists(_ name: String) -> Bool {
        if #available(iOS 13.0, *), UIImage(systemName: name) != nil { return true }
        return IconMap.table[name] != nil
    }

    private static func render(_ name: String, size: CGFloat, weight: UIFont.Weight) -> UIImage {
        if #available(iOS 13.0, *) {
            let config = UIImage.SymbolConfiguration(pointSize: size, weight: symbolWeight(weight))
            if let symbol = UIImage(systemName: name, withConfiguration: config) { return symbol }
        }
        return material(name, size: size * 1.2)
    }

    @available(iOS 13.0, *)
    private static func symbolWeight(_ weight: UIFont.Weight) -> UIImage.SymbolWeight {
        switch weight {
        case .bold, .heavy, .black: return .bold
        case .semibold: return .semibold
        case .medium: return .medium
        case .light, .thin, .ultraLight: return .light
        default: return .regular
        }
    }

    private static func material(_ name: String, size: CGFloat) -> UIImage {
        let entry = IconMap.table[name] ?? IconMap.table[name.replacingOccurrences(of: ".fill", with: "")]
            ?? (false, 0xe88e) // „info“ als Ersatz
        let names = loadFonts()
        guard let fontName = entry.outlined ? (names.outlined ?? names.regular) : names.regular,
              let font = UIFont(name: fontName, size: size),
              let scalar = Unicode.Scalar(entry.code) else {
            return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in }
        }
        let text = NSAttributedString(string: String(Character(scalar)), attributes: [.font: font, .foregroundColor: UIColor.black])
        let bounds = CGSize(width: size, height: size)
        return UIGraphicsImageRenderer(size: bounds).image { _ in
            let measured = text.size()
            text.draw(at: CGPoint(x: (bounds.width - measured.width) / 2, y: (bounds.height - measured.height) / 2))
        }
    }

    /** Registriert die Material-Schriften einmalig zur Laufzeit (kein `UIAppFonts` nötig). */
    private static func loadFonts() -> (regular: String?, outlined: String?) {
        if let names = fontNames { return names }
        func register(_ file: String, _ ext: String) -> String? {
            guard let url = Bundle.main.url(forResource: file, withExtension: ext)
                    ?? Bundle.main.url(forResource: file, withExtension: ext, subdirectory: "Fonts"),
                  let provider = CGDataProvider(url: url as CFURL),
                  let font = CGFont(provider) else { return nil }
            CTFontManagerRegisterGraphicsFont(font, nil)
            return font.postScriptName as String?
        }
        let names = (register("MaterialIcons-Regular", "ttf"), register("MaterialIconsOutlined-Regular", "otf"))
        fontNames = names
        return names
    }
}
