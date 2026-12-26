import SwiftUI

/// Animo's colors: white on black, plus the system tints in their dark variant.
enum Ink {
    static let secondary = Color.white.opacity(0.58)
    static let tertiary = Color.white.opacity(0.32)
    static let fill = Color.white.opacity(0.13)
    static let faint = Color.white.opacity(0.07)
    static let hairline = Color.white.opacity(0.10)

    static let orange = Color(.sRGB, red: 1, green: 0.624, blue: 0.039)
    static let green = Color(.sRGB, red: 0.188, green: 0.82, blue: 0.345)
    static let red = Color(.sRGB, red: 1, green: 0.271, blue: 0.227)
    static let blue = Color(.sRGB, red: 0.039, green: 0.518, blue: 1)
    static let yellow = Color(.sRGB, red: 1, green: 0.839, blue: 0.039)
    static let indigo = Color(.sRGB, red: 0.369, green: 0.361, blue: 0.902)
    static let cyan = Color(.sRGB, red: 0.392, green: 0.824, blue: 1)
    static let pink = Color(.sRGB, red: 1, green: 0.216, blue: 0.373)

    /// Animo's mother-of-pearl: the brand's five iridescent tints.
    static let pearl: [Color] = [
        Color(.sRGB, red: 0.992, green: 0.835, blue: 0.812),
        Color(.sRGB, red: 0.996, green: 0.918, blue: 0.824),
        Color(.sRGB, red: 0.835, green: 0.953, blue: 0.918),
        Color(.sRGB, red: 0.804, green: 0.886, blue: 1.0),
        Color(.sRGB, red: 0.886, green: 0.847, blue: 1.0),
    ]
}
