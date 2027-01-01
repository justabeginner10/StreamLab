import SwiftUI

/// How the inspector writes numbers. Missing values are always "Not reported".
enum InspectorFormat {
    static let missing = "Not reported"

    static func seconds(_ value: Double?) -> String {
        guard let value else { return missing }
        return "\(value.formatted(.number.precision(.fractionLength(1)))) s"
    }

    static func megabits(_ value: Double?) -> String {
        guard let value else { return missing }
        return "\((value / 1_000_000).formatted(.number.precision(.fractionLength(1)))) Mbps"
    }
}

extension Color {
    /// Two chart colors that stay apart for color-blind readers, each with its own
    /// step for light and dark mode.
    static let chartBlue = adaptive(light: 0x257DE0, dark: 0x338CED)
    static let chartOrange = adaptive(light: 0xF47230, dark: 0xE76624)
    static let chartProblem = Color(hex: 0xDC3C3D)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }

    private init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// A value with a plain explanation under it.
struct ExplainedValue: View {
    let title: String
    let value: String
    let explanation: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 12)
                Text(value).monospacedDigit().foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
            Text(explanation).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
