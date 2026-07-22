import AppKit
import SwiftUI

struct RomanPasswordField: NSViewRepresentable {
    @Binding var text: String
    let isSecure: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSTextField {
        let textField: NSTextField = isSecure ? NSSecureTextField() : NSTextField()
        textField.delegate = context.coordinator
        textField.placeholderString = "请输入密码"
        textField.isBordered = false
        textField.drawsBackground = false
        textField.focusRingType = .none
        (textField.cell as? NSTextFieldCell)?.allowedInputSourceLocales = [
            NSAllRomanInputSourcesLocaleIdentifier
        ]
        return textField
    }

    func updateNSView(_ textField: NSTextField, context: Context) {
        context.coordinator.text = $text
        if textField.stringValue != text {
            textField.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let textField = notification.object as? NSTextField else { return }
            let filtered = Self.printableASCII(from: textField.stringValue)
            if filtered != textField.stringValue {
                textField.stringValue = filtered
            }
            text.wrappedValue = filtered
        }

        private static func printableASCII(from value: String) -> String {
            String(value.filter { character in
                character.unicodeScalars.allSatisfy { scalar in
                    (0x20...0x7E).contains(scalar.value)
                }
            })
        }
    }
}
