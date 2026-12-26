import SwiftUI
import UIKit

/// The question field: grows to four lines, holds at most `limit` characters, and sends on the keyboard's
/// Send key. A `UITextView` underneath, because the vertical `TextField` turns Send into a newline and
/// does not redraw when its text is clipped or cleared by the store (QA-1, QA-2).
///
/// The space around the text is the text view's own (`inset`), so the view is as large as the rounded field
/// drawn behind it and a tap anywhere on the field takes focus. With the space added outside, only the line
/// of text in the middle did: a tap on the field's rim, or on the top edge of the text, brought no keyboard.
struct QuestionField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var limit: Int
    var isEnabled: Bool
    var onSend: () -> Void

    static let maxLines = 4
    /// Between the field's edge and its text.
    static let inset = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textContainerInset = Self.inset
        view.textContainer.lineFragmentPadding = 0
        view.returnKeyType = .send
        view.enablesReturnKeyAutomatically = true
        view.isScrollEnabled = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.accessibilityHint = "Up to \(limit) characters."
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if view.text != text, view.markedTextRange == nil {
            view.text = text
        }
        view.isEditable = isEnabled
        view.accessibilityLabel = placeholder
        view.textColor = isEnabled ? .label : .secondaryLabel
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 240
        let line = view.font?.lineHeight ?? 20
        let padding = Self.inset.top + Self.inset.bottom
        let fitted = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let cap = ceil(line * CGFloat(Self.maxLines)) + padding
        view.isScrollEnabled = fitted > cap
        return CGSize(width: width, height: max(ceil(line) + padding, min(fitted, cap)))
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var parent: QuestionField

        init(_ parent: QuestionField) { self.parent = parent }

        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            // The return key is Send. A pasted newline becomes a space.
            if replacement == "\n" {
                parent.onSend()
                view.resignFirstResponder()
                return false
            }
            let current = view.text ?? ""
            guard let swiftRange = Range(range, in: current) else { return false }
            let incoming = replacement.split(whereSeparator: \.isNewline).joined(separator: " ")
            let room = parent.limit - (current.count - current[swiftRange].count)
            if incoming == replacement, incoming.count <= room { return true }
            // Insert what fits ourselves, so the field never shows more than the store holds.
            let fitted = String(incoming.prefix(max(room, 0)))
            let updated = current.replacingCharacters(in: swiftRange, with: fitted)
            view.text = updated
            let caret = current.distance(from: current.startIndex, to: swiftRange.lowerBound) + fitted.count
            if let position = view.position(from: view.beginningOfDocument, offset: (updated.prefix(caret) as Substring).utf16.count) {
                view.selectedTextRange = view.textRange(from: position, to: position)
            }
            textViewDidChange(view)
            return false
        }

        func textViewDidChange(_ view: UITextView) {
            let value = String((view.text ?? "").prefix(parent.limit))
            if view.text != value { view.text = value }
            if parent.text != value { parent.text = value }
            view.invalidateIntrinsicContentSize()
        }
    }
}
