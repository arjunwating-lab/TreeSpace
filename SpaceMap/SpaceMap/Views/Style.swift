import SwiftUI
import UIKit

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static let folderFill = Color(light: 0xDFE3E8, dark: 0x34383E)
}

extension FileCategory {
    var color: Color {
        switch self {
        case .video: return Color(light: 0x257DE0, dark: 0x338CED)
        case .photo: return Color(light: 0xF47230, dark: 0xE76624)
        case .audio: return Color(light: 0x00B894, dark: 0x00A888)
        case .document: return Color(light: 0xF2A600, dark: 0xD28E05)
        case .archive: return Color(light: 0xEE7FAC, dark: 0xE24D8B)
        case .code: return Color(light: 0x008A17, dark: 0x0AAC23)
        case .other: return Color(light: 0x8A9099, dark: 0x7C828B)
        }
    }

    /// Yellow is too light to carry white text.
    var labelColor: Color { self == .document ? .black : .white }
}

extension Int64 {
    var formattedBytes: String { formatted(.byteCount(style: .file)) }
}

func percentText(_ part: Int64, of whole: Int64) -> String {
    guard whole > 0 else { return "0%" }
    let share = Double(part) / Double(whole)
    if share > 0 && share < 0.01 { return "<1%" }
    return share.formatted(.percent.precision(.fractionLength(0)))
}

/// A thin horizontal bar showing a share of a whole.
struct ShareBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(color)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}
