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
        // Die Material-Schrift kennt kein „fett“ — die Abbiegepfeile wären viel dünner als in der iOS-16-Version.
        if weight.rawValue >= UIFont.Weight.bold.rawValue, let arrow = BoldArrow.image(name, size: size) { return arrow }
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

/**
 * Dicke Abbiegepfeile mit runden Enden für iOS 12, nachgezeichnet nach den fetten SF-Symbolen.
 * Koordinaten in Vielfachen der Symbolgröße, Ursprung in der Bildmitte, y nach unten.
 */
private enum BoldArrow {
    private static let lineWidth: CGFloat = 0.19

    static func image(_ name: String, size: CGFloat) -> UIImage? {
        guard let path = outline(name) else { return nil }
        let side = size * 1.25
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            cg.translateBy(x: side / 2, y: side / 2)
            cg.scaleBy(x: size, y: size)
            UIColor.black.setStroke()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
    }

    private static func outline(_ name: String) -> UIBezierPath? {
        let path = UIBezierPath()
        func line(_ points: [(CGFloat, CGFloat)]) {
            for (index, point) in points.enumerated() {
                let target = CGPoint(x: point.0, y: point.1)
                if index == 0 { path.move(to: target) } else { path.addLine(to: target) }
            }
        }
        switch name {
        case "arrow.up":
            line([(-0.29, -0.08), (0, -0.37), (0.29, -0.08)])
            line([(0, -0.37), (0, 0.37)])
        case "arrow.up.left", "arrow.up.right":
            let side: CGFloat = name == "arrow.up.right" ? 1 : -1
            line([(-0.17 * side, -0.31), (0.31 * side, -0.31), (0.31 * side, 0.17)])
            line([(0.31 * side, -0.31), (-0.31 * side, 0.31)])
        case "arrow.turn.up.left", "arrow.turn.up.right":
            let side: CGFloat = name == "arrow.turn.up.right" ? 1 : -1
            line([(0.06 * side, -0.32), (0.38 * side, 0), (0.06 * side, 0.32)])
            line([(0.38 * side, 0), (-0.17 * side, 0)])
            path.addQuadCurve(to: CGPoint(x: -0.38 * side, y: 0.21), controlPoint: CGPoint(x: -0.38 * side, y: 0))
            path.addLine(to: CGPoint(x: -0.38 * side, y: 0.32))
        case "arrow.uturn.down":
            line([(0.34, 0.37), (0.34, -0.13)])
            path.addArc(withCenter: CGPoint(x: 0.1, y: -0.13), radius: 0.24, startAngle: 0, endAngle: .pi, clockwise: false)
            path.addLine(to: CGPoint(x: -0.14, y: 0.37))
            line([(-0.36, 0.15), (-0.14, 0.37), (0.08, 0.15)])
        case "arrow.triangle.merge":
            line([(-0.26, -0.11), (0, -0.37), (0.26, -0.11)])
            line([(0, -0.37), (0, 0.05)])
            line([(-0.32, 0.37), (0, 0.05), (0.32, 0.37)])
        default:
            return nil
        }
        return path
    }
}

/** Parkbank von vorn (dafür gibt es weder SF-Symbol noch passendes Material-Icon): zwei Lehnenbretter, Sitz, Beine. */
enum BenchIcon {
    /** x, y, Breite, Höhe in Anteilen der Kantenlänge; gleich in der iOS-16-Fassung (`BenchShape`). */
    private static let bars: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (0.06, 0.14, 0.88, 0.15), (0.06, 0.35, 0.88, 0.15), (0, 0.58, 1, 0.14),
        (0.17, 0.14, 0.09, 0.5), (0.74, 0.14, 0.09, 0.5), (0.1, 0.65, 0.1, 0.25), (0.8, 0.65, 0.1, 0.25),
    ]

    static func image(size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            UIColor.black.setFill()
            for bar in bars {
                let rect = CGRect(x: bar.0 * size, y: bar.1 * size, width: bar.2 * size, height: bar.3 * size)
                UIBezierPath(roundedRect: rect, cornerRadius: size * 0.04).fill()
            }
        }.withRenderingMode(.alwaysTemplate)
    }
}
