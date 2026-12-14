import SwiftUI
import UIKit

/// The Mac window's keyboard shortcuts (decision 0040). One table, so the buttons that carry them and the
/// tests agree on the keys.
enum MacShortcut: CaseIterable {
    case playPause, mark, back5, forward5, back1, forward1, undoMark, acceptMoment, dismissMoment, importGame

    var key: KeyEquivalent {
        switch self {
        case .playPause: .space
        case .mark: "m"
        case .back5, .back1: .leftArrow
        case .forward5, .forward1: .rightArrow
        case .undoMark: "z"
        case .acceptMoment: "a"
        case .dismissMoment: "d"
        case .importGame: "i"
        }
    }

    var modifiers: EventModifiers {
        switch self {
        case .back1, .forward1: .shift
        case .undoMark, .importGame: .command
        default: []
        }
    }

    /// Seconds a step shortcut moves the playhead; nil for the others.
    var stepSeconds: Double? {
        switch self {
        case .back5: -5
        case .forward5: 5
        case .back1: -1
        case .forward1: 1
        default: nil
        }
    }

    /// Plain keys type text, so while a text field is being edited they belong to it. Command shortcuts
    /// stay on, except Undo Mark: there Command-Z undoes the typing.
    func isActive(whileEditingText editing: Bool) -> Bool {
        guard editing else { return true }
        return self == .importGame
    }
}

/// Whether a text field or text view is being edited anywhere in the app, from UIKit's own begin and end
/// notifications (SwiftUI's text fields are UIKit ones underneath).
@MainActor @Observable
final class TextEditingMonitor {
    static let shared = TextEditingMonitor()

    private(set) var isEditing = false
    @ObservationIgnored private var editors: Set<ObjectIdentifier> = []
    /// The field being typed in, for Undo Typing.
    @ObservationIgnored private weak var editor: UIResponder?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    init(center: NotificationCenter = .default) {
        let began = [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification]
        let ended = [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification]
        for name in began {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let responder = note.object as? UIResponder
                MainActor.assumeIsolated { self?.update(responder, editing: true) }
            })
        }
        for name in ended {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let responder = note.object as? UIResponder
                MainActor.assumeIsolated { self?.update(responder, editing: false) }
            })
        }
    }

    /// Command-Z while typing: the field's own undo, since the Edit menu's Undo is Undo Mark otherwise.
    func undoTyping() {
        editor?.undoManager?.undo()
    }

    private func update(_ responder: UIResponder?, editing: Bool) {
        guard let responder else { return }
        if editing {
            editors.insert(ObjectIdentifier(responder))
            editor = responder
        } else {
            editors.remove(ObjectIdentifier(responder))
            if editor === responder { editor = nil }
        }
        isEditing = !editors.isEmpty
    }
}

extension View {
    /// Gives a button one of the Mac window's shortcuts; off while text is being edited, so typing an "m"
    /// in a search box never marks.
    func macShortcut(_ shortcut: MacShortcut) -> some View {
        modifier(MacShortcutModifier(shortcut: shortcut))
    }
}

private struct MacShortcutModifier: ViewModifier {
    let shortcut: MacShortcut
    @State private var monitor = TextEditingMonitor.shared

    func body(content: Content) -> some View {
        content.keyboardShortcut(
            shortcut.isActive(whileEditingText: monitor.isEditing) ? KeyboardShortcut(shortcut.key, modifiers: shortcut.modifiers) : nil
        )
    }
}
