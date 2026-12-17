import SwiftUI
import UIKit

/// The panel sheet's lowest detent: tall enough for the header line and the Talk / Notebook / People
/// control at the player's text size. 96 pt at the default size; grows with Dynamic Type, but never past
/// 40% of the screen so the scene stays in view (QA-13).
struct PeekDetent: CustomPresentationDetent {
    static let base: CGFloat = 96

    static func height(in context: Context) -> CGFloat? {
        let category = UIContentSizeCategory(context.dynamicTypeSize)
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let scaled = UIFontMetrics(forTextStyle: .headline).scaledValue(for: base, compatibleWith: traits)
        return min(max(base, scaled), context.maxDetentValue * 0.4)
    }
}
