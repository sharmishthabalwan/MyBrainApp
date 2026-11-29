import SwiftUI
import UIKit

@MainActor
final class NoteDetailDraft: ObservableObject {
    let id: UUID
    @Published var title: String
    @Published var body: String
    @Published private(set) var saving = false
    @Published private(set) var error: String?
    private var savedTitle: String
    private var savedBody: String
    private var revision: Int64?
    private var pendingSave: Task<Bool, Never>?

    init(id: UUID, note: Note?) {
        self.id = id
        title = note?.title ?? ""
        body = note?.content ?? ""
        savedTitle = note?.title ?? ""
        savedBody = note?.content ?? ""
        revision = note?.revision
    }

    var hasChanges: Bool { title != savedTitle || body != savedBody }

    func refresh(_ note: Note) {
        guard !hasChanges, !saving else { return }
        title = note.title
        body = note.content
        savedTitle = title
        savedBody = body
        revision = note.revision
    }

    func save(using persist: @escaping @MainActor (UUID, String, String, Int64) async throws -> Note) async -> Bool {
        if let pendingSave { return await pendingSave.value }
        guard hasChanges else { return true }
        guard let revision else {
            error = NoteStoreError.missingNote.localizedDescription
            return false
        }
        let title = title
        let body = body
        saving = true
        error = nil
        let task = Task { @MainActor in
            do {
                let note = try await persist(id, title, body, revision)
                savedTitle = note.title
                savedBody = note.content
                self.revision = note.revision
                return !hasChanges
            } catch {
                self.error = error.localizedDescription
                return false
            }
        }
        pendingSave = task
        let success = await task.value
        pendingSave = nil
        saving = false
        return success
    }
}

/// UITextView keeps web links interactive until the user taps ordinary text to edit.
struct InlineNoteBody: UIViewRepresentable {
    @Binding var text: String
    var enabled: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.isEditable = false
        view.isSelectable = true
        view.adjustsFontForContentSizeCategory = true
        view.delegate = context.coordinator
        view.accessibilityIdentifier = "noteContent"
        view.accessibilityLabel = "Note text"
        view.accessibilityHint = "Tap text to edit. Tap a link to open it."
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.beginEditing(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        let font = UIFont.preferredFont(forTextStyle: .body)
        view.isUserInteractionEnabled = enabled
        if view.text != text || context.coordinator.fontSize != font.pointSize {
            let selection = view.selectedRange
            view.attributedText = Self.formatted(text, font: font, includeLinks: !view.isEditable)
            context.coordinator.fontSize = font.pointSize
            if selection.location <= view.text.utf16.count {
                view.selectedRange = NSRange(location: selection.location, length: min(selection.length, view.text.utf16.count - selection.location))
            }
        }
        view.typingAttributes = [.font: font, .foregroundColor: UIColor.label]
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(44, ceil(size.height)))
    }

    static func formatted(_ text: String, font: UIFont, includeLinks: Bool) -> NSAttributedString {
        let value = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.label])
        if includeLinks, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            for link in detector.matches(in: text, range: NSRange(location: 0, length: value.length)) {
                guard let url = link.url, ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { continue }
                value.addAttributes([.link: url, .foregroundColor: UIColor.systemIndigo, .underlineStyle: NSUnderlineStyle.single.rawValue], range: link.range)
            }
        }
        return value
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: InlineNoteBody
        var fontSize: CGFloat?

        init(_ parent: InlineNoteBody) { self.parent = parent }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let view = gestureRecognizer.view as? UITextView, !view.isEditable else { return false }
            let point = touch.location(in: view)
            let index = view.layoutManager.glyphIndex(for: point, in: view.textContainer)
            guard index < view.layoutManager.numberOfGlyphs else { return true }
            let glyph = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: index, length: 1), in: view.textContainer)
            let character = view.layoutManager.characterIndexForGlyph(at: index)
            return !(glyph.contains(point) && character < view.attributedText.length &&
                     view.attributedText.attribute(.link, at: character, effectiveRange: nil) != nil)
        }

        @objc func beginEditing(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? UITextView, parent.enabled else { return }
            view.isEditable = true
            view.attributedText = InlineNoteBody.formatted(parent.text, font: UIFont.preferredFont(forTextStyle: .body), includeLinks: false)
            view.becomeFirstResponder()
            if let position = view.closestPosition(to: recognizer.location(in: view)) {
                view.selectedTextRange = view.textRange(from: position, to: position)
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            textView.isEditable = false
            textView.attributedText = InlineNoteBody.formatted(parent.text, font: UIFont.preferredFont(forTextStyle: .body), includeLinks: true)
        }
    }
}
