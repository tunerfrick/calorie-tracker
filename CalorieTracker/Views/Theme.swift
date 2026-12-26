import SwiftUI

extension Color {
    /// One fixed colour per measure, used the same way on every screen.
    static let food = adaptive(light: 0xF47230, dark: 0xE76624)
    static let steps = adaptive(light: 0x257DE0, dark: 0x338CED)
    static let sleep = adaptive(light: 0x6A4CE2, dark: 0x9887EF)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

extension Double {
    var whole: String { formatted(.number.precision(.fractionLength(0))) }

    /// 7.5 hours -> "7h 30m"
    var hoursAndMinutes: String {
        let minutes = Int((self * 60).rounded())
        return "\(minutes / 60)h \(minutes % 60)m"
    }
}

extension UIImage {
    /// Shrinks a camera photo so uploads are quick and cheap. Redrawing also drops location metadata.
    func jpeg(maxSide: CGFloat, quality: CGFloat = 0.8) -> Data? {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: quality) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
