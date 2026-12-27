import UIKit

/// Hỗ trợ chạm ra ngoài vùng nhập liệu để ẩn bàn phím và gắn nút "Ẩn bàn phím" nhẹ nhàng, không gây lag.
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
    }

    @objc private func handleTextInputBegin(_ notification: Notification) {
        if let textField = notification.object as? UITextField {
            if let window = textField.window {
                installTapGestureIfNeeded(on: window)
            }
            if textField.inputAccessoryView == nil {
                textField.inputAccessoryView = makeDismissToolbar()
            }
        } else if let textView = notification.object as? UITextView {
            if let window = textView.window {
                installTapGestureIfNeeded(on: window)
            }
            if textView.inputAccessoryView == nil {
                textView.inputAccessoryView = makeDismissToolbar()
            }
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

    private func makeDismissToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
        toolbar.barStyle = .default
        toolbar.isTranslucent = true
        toolbar.sizeToFit()

        let flexSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let doneButton = UIBarButtonItem(
            title: "Ẩn bàn phím",
            style: .done,
            target: self,
            action: #selector(dismissKeyboardAction)
        )
        doneButton.tintColor = UIColor.systemBlue

        toolbar.items = [flexSpace, doneButton]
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
