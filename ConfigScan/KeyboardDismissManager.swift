import UIKit

/// Tự động gắn thanh công cụ có nút "Ẩn bàn phím" cho mọi bàn phím trong toàn bộ ứng dụng.
final class KeyboardDismissManager: NSObject {
    static let shared = KeyboardDismissManager()

    private var isInstalled = false

    private override init() {
        super.init()
    }

    func install() {
        guard !isInstalled else { return }
        isInstalled = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTextInputBegin(_:)),
            name: UITextField.textDidBeginEditingNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTextInputBegin(_:)),
            name: UITextView.textDidBeginEditingNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleKeyboardWillShow),
            name: UIResponder.keyboardWillShowNotification,
            object: nil
        )
    }

    @objc private func handleTextInputBegin(_ notification: Notification) {
        if let textField = notification.object as? UITextField {
            attachToolbarIfNeeded(to: textField)
        } else if let textView = notification.object as? UITextView {
            attachToolbarIfNeeded(to: textView)
        }
    }

    @objc private func handleKeyboardWillShow() {
        guard let window = activeKeyWindow(),
              let responder = findFirstResponder(in: window) else {
            return
        }
        if let textField = responder as? UITextField {
            attachToolbarIfNeeded(to: textField)
        } else if let textView = responder as? UITextView {
            attachToolbarIfNeeded(to: textView)
        }
    }

    private func attachToolbarIfNeeded(to textField: UITextField) {
        guard textField.inputAccessoryView == nil else { return }
        textField.inputAccessoryView = makeDismissToolbar()
        textField.reloadInputViews()
    }

    private func attachToolbarIfNeeded(to textView: UITextView) {
        guard textView.inputAccessoryView == nil else { return }
        textView.inputAccessoryView = makeDismissToolbar()
        textView.reloadInputViews()
    }

    private func makeDismissToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
        toolbar.barStyle = .default
        toolbar.isTranslucent = true
        toolbar.sizeToFit()

        let flexSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let hideImage = UIImage(systemName: "keyboard.chevron.compact.down")
        let iconButton = UIBarButtonItem(
            image: hideImage,
            style: .plain,
            target: self,
            action: #selector(dismissKeyboardAction)
        )
        let doneButton = UIBarButtonItem(
            title: "Ẩn bàn phím",
            style: .done,
            target: self,
            action: #selector(dismissKeyboardAction)
        )
        doneButton.tintColor = UIColor.systemBlue
        iconButton.tintColor = UIColor.systemBlue

        toolbar.items = [flexSpace, iconButton, doneButton]
        return toolbar
    }

    @objc private func dismissKeyboardAction() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private func activeKeyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    private func findFirstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder {
            return view
        }
        for subview in view.subviews {
            if let found = findFirstResponder(in: subview) {
                return found
            }
        }
        return nil
    }
}
