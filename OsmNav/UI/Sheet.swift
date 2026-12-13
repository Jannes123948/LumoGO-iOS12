import UIKit

/** Höhen eines Blatts (`presentationDetents`). */
enum SheetDetent {
    case medium, large
}

/** Blätter mit eigener Wunschhöhe (`presentationDetents`). */
protocol SheetSizing {
    var preferredDetents: [SheetDetent] { get }
}

/** Navigations-Controller für Blätter: Leiste im gewählten Design, Theme-Wechsel sofort. */
final class SheetNavigationController: UINavigationController {
    var onDismiss: (() -> Void)?

    override init(rootViewController: UIViewController) {
        super.init(rootViewController: rootViewController)
        applyTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(applyTheme), name: Theme.didChange, object: nil)
    }

    override init(nibName: String?, bundle: Bundle?) { super.init(nibName: nibName, bundle: bundle) }
    required init?(coder: NSCoder) { fatalError() }

    @objc func applyTheme() {
        navigationBar.barStyle = Theme.isDark ? .black : .default
        navigationBar.tintColor = Theme.tint
        navigationBar.titleTextAttributes = [.foregroundColor: Theme.label]
        view.tintColor = Theme.tint
        if #available(iOS 13.0, *) { overrideUserInterfaceStyle = Theme.isDark ? .dark : .light }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { Theme.isDark ? .lightContent : .default }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            onDismiss?()
            onDismiss = nil
        }
    }
}

extension UIViewController {
    /** Oberster präsentierter Controller (zum Präsentieren von überall). */
    var topmost: UIViewController {
        var top: UIViewController = self
        while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    /**
     * Blatt zeigen: [controller] in einer Navigationsleiste; „Fertig“ wird bei Formularen ergänzt.
     * [onDismiss] läuft, sobald das Blatt (auch per Wischen) geschlossen ist.
     */
    @discardableResult
    func presentSheet(_ controller: UIViewController, detents: [SheetDetent] = [.large], onDismiss: (() -> Void)? = nil) -> SheetNavigationController {
        if let form = controller as? FormViewController {
            form.showsDoneButton = true
        }
        let detents = (controller as? SheetSizing)?.preferredDetents ?? detents
        let nav = (controller as? SheetNavigationController) ?? SheetNavigationController(rootViewController: controller)
        nav.onDismiss = onDismiss
        if #available(iOS 15.0, *) {
            nav.modalPresentationStyle = .pageSheet
            if let sheet = nav.sheetPresentationController {
                sheet.detents = detents.map { $0 == .medium ? .medium() : .large() }
                sheet.prefersGrabberVisible = detents.count > 1
            }
        } else if #available(iOS 13.0, *), detents.first != .medium {
            // iOS 13/14: `pageSheet` ist schon die Karte mit Abstand oben.
            nav.modalPresentationStyle = .pageSheet
        } else {
            // iOS 12 (pageSheet wäre dort Vollbild) und halbe Blätter bis iOS 14: eigenes Blatt.
            nav.modalPresentationStyle = .custom
            nav.transitioningDelegate = detents.first == .medium ? HalfSheetTransition.medium : HalfSheetTransition.large
        }
        topmost.present(nav, animated: true)
        return nav
    }

    /** Einfache Meldung mit OK. */
    func showAlert(_ title: String, message: String?, onClose: (() -> Void)? = nil) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("OK"), style: .cancel) { _ in onClose?() })
        topmost.present(alert, animated: true)
    }

    /** Bestätigung (`confirmationDialog` mit einer zerstörenden Aktion). */
    func confirm(_ title: String, message: String? = nil, action: String, destructive: Bool = true, sourceView: UIView? = nil, _ handler: @escaping () -> Void) {
        let sheet = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: action, style: destructive ? .destructive : .default) { _ in handler() })
        sheet.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel))
        presentActionSheet(sheet, from: sourceView)
    }

    /** Auswahl wie SwiftUI `Menu`/`confirmationDialog`. */
    func presentActionSheet(_ sheet: UIAlertController, from sourceView: UIView? = nil) {
        if let popover = sheet.popoverPresentationController {
            let anchor = sourceView ?? view!
            popover.sourceView = anchor
            popover.sourceRect = sourceView?.bounds ?? CGRect(x: anchor.bounds.midX, y: anchor.bounds.midY, width: 1, height: 1)
        }
        topmost.present(sheet, animated: true)
    }

    /** Textabfrage (`alert` mit TextField). */
    func askText(_ title: String, message: String?, placeholder: String, initial: String = "", action: String,
                 keyboard: UIKeyboardType = .default, _ handler: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = placeholder
            field.text = initial
            field.keyboardType = keyboard
            field.clearButtonMode = .whileEditing
            field.autocapitalizationType = .sentences
        }
        alert.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel))
        alert.addAction(UIAlertAction(title: action, style: .default) { _ in handler(alert.textFields?.first?.text ?? "") })
        topmost.present(alert, animated: true)
    }

    /** Teilen-Blatt (`ShareLink`/`UIActivityViewController`). */
    func share(_ items: [Any], from sourceView: UIView? = nil) {
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            let anchor = sourceView ?? view!
            popover.sourceView = anchor
            popover.sourceRect = sourceView?.bounds ?? CGRect(x: anchor.bounds.midX, y: anchor.bounds.midY, width: 1, height: 1)
        }
        topmost.present(activity, animated: true)
    }
}

/** Aktion für `UIAlertController`-Menüs mit kurzer Schreibweise. */
func menuAction(_ title: String, destructive: Bool = false, _ handler: @escaping () -> Void) -> UIAlertAction {
    UIAlertAction(title: title, style: destructive ? .destructive : .default) { _ in handler() }
}

/** Menü ohne Titel. */
func makeMenu(_ actions: [UIAlertAction?]) -> UIAlertController {
    makeMenu(nil, actions)
}

func makeMenu(_ title: String?, message: String? = nil, _ actions: [UIAlertAction?]) -> UIAlertController {
    let sheet = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
    for action in actions.compactMap({ $0 }) { sheet.addAction(action) }
    sheet.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel))
    return sheet
}

// MARK: - Blatt für iOS 12–14

/**
 * Blatt wie ab iOS 13: halbe Höhe ([startsExpanded] = false) oder als Karte mit Abstand oben, der
 * Bildschirm dahinter wird leicht verkleinert. Am Griff/an der Leiste nach oben ziehen = volle Höhe,
 * nach unten = schließen.
 */
final class HalfSheetTransition: NSObject, UIViewControllerTransitioningDelegate {
    static let medium = HalfSheetTransition(expanded: false)
    static let large = HalfSheetTransition(expanded: true)
    private let expanded: Bool

    private init(expanded: Bool) {
        self.expanded = expanded
    }

    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        HalfSheetPresentationController(presentedViewController: presented, presenting: presenting, expanded: expanded)
    }
}

final class HalfSheetPresentationController: UIPresentationController, UIGestureRecognizerDelegate {
    private let dimming = UIView()
    private let grabber = UIView()
    private var expanded: Bool
    private let startedExpanded: Bool
    private var dragOffset: CGFloat = 0
    /** Nur über dieser Höhe (Griff + Navigationsleiste) zieht man das Blatt. */
    private static let dragArea: CGFloat = 60

    init(presentedViewController: UIViewController, presenting: UIViewController?, expanded: Bool) {
        self.expanded = expanded
        startedExpanded = expanded
        super.init(presentedViewController: presentedViewController, presenting: presenting)
    }

    /** Oberkante des voll aufgezogenen Blatts: Statusleiste + Abstand, wie die Karten-Blätter ab iOS 13. */
    private func expandedTop(_ container: UIView) -> CGFloat {
        max(container.safeAreaInsets.top, 20) + 12
    }

    override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView else { return .zero }
        let bounds = container.bounds
        let minTop = expandedTop(container)
        let top = expanded ? minTop : bounds.height * 0.5
        let y = max(top + dragOffset, minTop)
        // Beim Hochziehen mitwachsen — sonst klafft unten eine Lücke, durch die die Karte scheint.
        return CGRect(x: 0, y: y, width: bounds.width, height: max(bounds.height - y, bounds.height - top))
    }

    /** Hintergrund verkleinern, solange das Blatt voll aufgezogen ist (nur beim obersten Blatt). */
    private func applyBackdrop() {
        guard let presenting = presentingViewController.view else { return }
        let shrink = expanded && !(presentingViewController.presentationController is HalfSheetPresentationController)
        let scale: CGFloat = shrink ? 0.93 : 1
        presenting.transform = CGAffineTransform(scaleX: scale, y: scale)
        presenting.layer.cornerRadius = shrink ? 10 : 0
        presenting.clipsToBounds = shrink
    }

    private func resetBackdrop() {
        guard let presenting = presentingViewController.view else { return }
        presenting.transform = .identity
        presenting.layer.cornerRadius = 0
        presenting.clipsToBounds = false
    }

    override func presentationTransitionWillBegin() {
        guard let container = containerView else { return }
        dimming.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        dimming.alpha = 0
        container.addSubview(dimming)
        dimming.frame = container.bounds
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dimming.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismissTapped)))
        presentedViewController.transitionCoordinator?.animate(alongsideTransition: { _ in
            self.dimming.alpha = 1
            self.applyBackdrop()
        })
    }

    override func presentationTransitionDidEnd(_ completed: Bool) {
        guard completed, let presented = presentedView else {
            resetBackdrop()
            return
        }
        presented.layer.cornerRadius = 12
        presented.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        presented.clipsToBounds = true
        grabber.backgroundColor = UIColor.gray.withAlphaComponent(0.5)
        grabber.layer.cornerRadius = 2.5
        grabber.frame = CGRect(x: (presented.bounds.width - 36) / 2, y: 5, width: 36, height: 5)
        grabber.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        presented.addSubview(grabber)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.delegate = self
        presented.addGestureRecognizer(pan)
    }

    override func dismissalTransitionWillBegin() {
        presentedViewController.transitionCoordinator?.animate(alongsideTransition: { _ in
            self.dimming.alpha = 0
            self.resetBackdrop()
        })
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        if completed {
            dimming.removeFromSuperview()
            resetBackdrop()
        } else {
            applyBackdrop()
        }
    }

    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        presentedView?.frame = frameOfPresentedViewInContainerView
        if let presented = presentedView { presented.bringSubviewToFront(grabber) }
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let presented = presentedView, let pan = recognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: presented)
        return pan.location(in: presented).y < Self.dragArea && abs(velocity.y) > abs(velocity.x)
    }

    @objc private func dismissTapped() {
        presentedViewController.view.endEditing(true)
        presentedViewController.dismiss(animated: true)
    }

    @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
        guard let container = containerView else { return }
        let translation = recognizer.translation(in: container).y
        switch recognizer.state {
        case .changed:
            dragOffset = translation
            presentedView?.frame = frameOfPresentedViewInContainerView
        case .ended, .cancelled:
            let velocity = recognizer.velocity(in: container).y
            dragOffset = 0
            if translation > 120 || velocity > 900 {
                if expanded && translation < container.bounds.height * 0.35 && self.canCollapse {
                    expanded = false
                } else {
                    presentedViewController.view.endEditing(true)
                    presentedViewController.dismiss(animated: true)
                    return
                }
            } else if translation < -60 || velocity < -900 {
                expanded = true
            }
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [], animations: {
                self.presentedView?.frame = self.frameOfPresentedViewInContainerView
                self.applyBackdrop()
            })
        default:
            break
        }
    }

    /** Große Blätter (nur `.large`) schrumpfen nicht auf halbe Höhe, sondern schließen. */
    private var canCollapse: Bool { !startedExpanded }
}
