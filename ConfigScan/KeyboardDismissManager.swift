import UIKit

/// Tự động gắn thanh công cụ có nút "Ẩn bàn phím" cho mọi bàn phím (kể cả SecureField / sheet)
/// và hỗ trợ chạm ra ngoài vùng nhập liệu để thu gọn bàn phím.
final class KeyboardDismissManager: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismissManager()

    private var isInstalled = false
    private var attachedWindowIds = Set<ObjectIdentifier>()

    private override init() {
        super.init()
    }

    static func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleKeyboardWillShow),
            name: UIResponder.keyboardDidShowNotification,
            object: nil
        )
    }

    @objc private func handleTextInputBegin(_ notification: Notification) {
        if let textField = notification.object as? UITextField {
            attachToolbarIfNeeded(to: textField)
        } else if let textView = notification.object as? UITextView {
            attachToolbarIfNeeded(to: textView)
        }
        DispatchQueue.main.async { [weak self] in
            self?.attachToAllWindowsAndInputs()
        }
    }

    @objc private func handleKeyboardWillShow() {
        DispatchQueue.main.async { [weak self] in
            self?.attachToAllWindowsAndInputs()
        }
    }

    private func attachToAllWindowsAndInputs() {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }

        for window in windows {
            installTapGestureIfNeeded(on: window)
            attachToolbarRecursively(in: window)
        }
    }

    private func installTapGestureIfNeeded(on window: UIWindow) {
        let oid = ObjectIdentifier(window)
        guard !attachedWindowIds.contains(oid) else { return }
        attachedWindowIds.insert(oid)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleOutsideTap))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        window.addGestureRecognizer(tap)
    }

    private func attachToolbarRecursively(in view: UIView) {
        if let textField = view as? UITextField {
            attachToolbarIfNeeded(to: textField)
        } else if let textView = view as? UITextView {
            attachToolbarIfNeeded(to: textView)
        }
        for subview in view.subviews {
            attachToolbarRecursively(in: subview)
        }
    }

    private func attachToolbarIfNeeded(to textField: UITextField) {
        if textField.inputAccessoryView == nil {
            textField.inputAccessoryView = makeDismissToolbar()
        }
        if textField.isFirstResponder {
            textField.reloadInputViews()
        }
    }

    private func attachToolbarIfNeeded(to textView: UITextView) {
        if textView.inputAccessoryView == nil {
            textView.inputAccessoryView = makeDismissToolbar()
        }
        if textView.isFirstResponder {
            textView.reloadInputViews()
        }
    }

    private func makeDismissToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
        toolbar.barStyle = .default
        toolbar.isTranslucent = true
        toolbar.sizeToFit()

        let flexSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let iconButton = UIBarButtonItem(
            image: UIImage(systemName: "keyboard.chevron.compact.down"),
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
        Self.dismissKeyboard()
    }

    @objc private func handleOutsideTap() {
        Self.dismissKeyboard()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current: UIView? = touch.view
        while let v = current {
            if v is UITextField || v is UITextView || v is UIControl {
                return false
            }
            current = v.superview
        }
        return true
    }
}
