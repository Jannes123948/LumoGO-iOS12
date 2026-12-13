import UIKit

/** Lese-/Schreibzugriff auf einen Wert (Ersatz für SwiftUI-`Binding`). */
struct Bind<Value> {
    let get: () -> Value
    let set: (Value) -> Void

    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        self.get = get
        self.set = set
    }

    static func constant(_ value: Value) -> Bind<Value> { Bind(get: { value }, set: { _ in }) }

    var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue) }
    }

    /** Nach dem Setzen zusätzlich [after] ausführen. */
    func onSet(_ after: @escaping (Value) -> Void) -> Bind<Value> {
        Bind(get: get, set: { set($0); after($0) })
    }
}

extension AppSettings {
    func bind<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Bind<Value> {
        Bind(get: { self[keyPath: keyPath] }, set: { self[keyPath: keyPath] = $0 })
    }
}

extension Bind where Value == UInt32 {
    /** Nicht-optionale Farbe als optionale (für Farbzeilen ohne „Automatisch“). */
    var asOptional: Bind<UInt32?> { Bind<UInt32?>(get: { self.get() }, set: { if let v = $0 { self.set(v) } }) }
}

/** Farbiges Symbol-Kästchen wie in den iPhone-Einstellungen. */
struct FormIcon {
    var symbol: String
    var color: UIColor
    var foreground: UIColor = .white
    var border = false

    init(_ symbol: String, _ color: UIColor, foreground: UIColor = .white, border: Bool = false) {
        self.symbol = symbol
        self.color = color
        self.foreground = foreground
        self.border = border
    }
}

/** Farben der Symbol-Kästchen (SwiftUI-Systemfarben). */
enum SysColor {
    static let green = UIColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 1)
    static let blue = UIColor(red: 0, green: 0.48, blue: 1, alpha: 1)
    static let orange = UIColor(red: 1, green: 0.58, blue: 0, alpha: 1)
    static let red = UIColor(red: 1, green: 0.23, blue: 0.19, alpha: 1)
    static let purple = UIColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1)
    static let pink = UIColor(red: 1, green: 0.18, blue: 0.33, alpha: 1)
    static let indigo = UIColor(red: 0.35, green: 0.34, blue: 0.84, alpha: 1)
    static let teal = UIColor(red: 0.19, green: 0.69, blue: 0.78, alpha: 1)
    static let cyan = UIColor(red: 0.2, green: 0.68, blue: 0.9, alpha: 1)
    static let mint = UIColor(red: 0, green: 0.78, blue: 0.75, alpha: 1)
    static let brown = UIColor(red: 0.64, green: 0.52, blue: 0.37, alpha: 1)
    static let yellow = UIColor(red: 1, green: 0.8, blue: 0, alpha: 1)
    static let gray = UIColor(red: 0.56, green: 0.56, blue: 0.58, alpha: 1)
}

struct FormSwipeAction {
    let title: String
    let color: UIColor
    let destructive: Bool
    let handler: () -> Void

    static func delete(_ handler: @escaping () -> Void) -> FormSwipeAction {
        FormSwipeAction(title: L("Löschen"), color: Theme.red, destructive: true, handler: handler)
    }
}

/** Eine Zeile eines Formulars. */
final class FormRow {
    enum Kind {
        case plain
        case navigation(() -> UIViewController?)
        case action(() -> Void)
        case toggle(Bind<Bool>)
        case picker(options: [(title: String, value: AnyHashable)], selection: Bind<AnyHashable>, footer: String?)
        case slider(Bind<Double>, range: ClosedRange<Double>, step: Double?)
        case stepper(Bind<Double>, range: ClosedRange<Double>, step: Double)
        case textField(Bind<String>, placeholder: String, keyboard: UIKeyboardType, secure: Bool)
        case segmented([String], Bind<Int>)
        case custom(make: () -> UIView, update: (UIView) -> Void)
        case checkmark(Bool, () -> Void)
    }

    let id: String
    var kind: Kind
    var title: String
    var subtitle: String?
    var value: String?
    var icon: FormIcon?
    var titleColor: UIColor?
    var titleFont: UIFont?
    var subtitleColor: UIColor?
    var subtitleFont: UIFont?
    var enabled = true
    var subtitleLines = 0
    var titleLines = 0
    /** Eigene Ansicht rechts (z.B. Farbpunkte). */
    var trailing: (() -> UIView)?
    var trailingKey: String?
    var swipeActions: [FormSwipeAction] = []
    var leadingSwipeActions: [FormSwipeAction] = []
    /** Rand null + durchsichtig (Kopfkarten). */
    var bare = false
    var accessory: UITableViewCell.AccessoryType?
    var onLongPress: (() -> Void)?
    /** Antippen einer eigenen Zeile (`.custom`) — `kind` bleibt `.custom`, sonst fehlte der Inhalt. */
    var onTap: (() -> Void)?

    init(id: String, kind: Kind, title: String = "") {
        self.id = id
        self.kind = kind
        self.title = title
    }

    // MARK: Fabriken

    static func plain(_ title: String, id: String? = nil, subtitle: String? = nil, value: String? = nil, icon: FormIcon? = nil) -> FormRow {
        let row = FormRow(id: id ?? "plain:" + title, kind: .plain, title: title)
        row.subtitle = subtitle
        row.value = value
        row.icon = icon
        return row
    }

    static func link(_ title: String, id: String? = nil, icon: FormIcon? = nil, value: String? = nil, subtitle: String? = nil,
                     destination: @escaping () -> UIViewController?) -> FormRow {
        let row = FormRow(id: id ?? "link:" + title, kind: .navigation(destination), title: title)
        row.icon = icon
        row.value = value
        row.subtitle = subtitle
        return row
    }

    static func button(_ title: String, id: String? = nil, icon: FormIcon? = nil, role: ButtonRole = .normal,
                       subtitle: String? = nil, value: String? = nil, action: @escaping () -> Void) -> FormRow {
        let row = FormRow(id: id ?? "button:" + title, kind: .action(action), title: title)
        row.icon = icon
        row.subtitle = subtitle
        row.value = value
        switch role {
        case .normal: row.titleColor = nil
        case .destructive: row.titleColor = Theme.red
        case .plain: row.titleColor = Theme.label
        }
        row.role = role
        return row
    }

    enum ButtonRole { case normal, destructive, plain }
    var role: ButtonRole = .plain

    static func toggle(_ title: String, id: String? = nil, icon: FormIcon? = nil, subtitle: String? = nil, isOn: Bind<Bool>) -> FormRow {
        let row = FormRow(id: id ?? "toggle:" + title, kind: .toggle(isOn), title: title)
        row.icon = icon
        row.subtitle = subtitle
        return row
    }

    static func picker<T: Hashable>(_ title: String, id: String? = nil, icon: FormIcon? = nil, options: [(String, T)],
                                    selection: Bind<T>, footer: String? = nil) -> FormRow {
        let erased = Bind<AnyHashable>(get: { AnyHashable(selection.get()) }, set: { if let v = $0.base as? T { selection.set(v) } })
        let row = FormRow(id: id ?? "picker:" + title, kind: .picker(options: options.map { ($0.0, AnyHashable($0.1)) }, selection: erased, footer: footer), title: title)
        row.icon = icon
        row.value = options.first { $0.1 == selection.get() }?.0
        return row
    }

    static func slider(_ title: String, id: String? = nil, icon: FormIcon? = nil, value: Bind<Double>, in range: ClosedRange<Double>,
                       step: Double? = nil, valueText: String? = nil) -> FormRow {
        let row = FormRow(id: id ?? "slider:" + title, kind: .slider(value, range: range, step: step), title: title)
        row.icon = icon
        row.value = valueText
        return row
    }

    static func stepper(_ title: String, id: String? = nil, icon: FormIcon? = nil, value: Bind<Double>, in range: ClosedRange<Double>,
                        step: Double = 1, subtitle: String? = nil) -> FormRow {
        let row = FormRow(id: id ?? "stepper:" + title, kind: .stepper(value, range: range, step: step), title: title)
        row.icon = icon
        row.subtitle = subtitle
        return row
    }

    static func intStepper(_ title: String, id: String? = nil, icon: FormIcon? = nil, value: Bind<Int>, in range: ClosedRange<Int>,
                           step: Int = 1, subtitle: String? = nil) -> FormRow {
        stepper(title, id: id, icon: icon,
                value: Bind(get: { Double(value.get()) }, set: { value.set(Int($0.rounded())) }),
                in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step), subtitle: subtitle)
    }

    static func textField(_ placeholder: String, id: String? = nil, text: Bind<String>, title: String = "",
                          keyboard: UIKeyboardType = .default, secure: Bool = false) -> FormRow {
        FormRow(id: id ?? "text:" + placeholder, kind: .textField(text, placeholder: placeholder, keyboard: keyboard, secure: secure), title: title)
    }

    static func segmented(_ options: [String], id: String, selection: Bind<Int>) -> FormRow {
        FormRow(id: id, kind: .segmented(options, selection))
    }

    static func custom(id: String, bare: Bool = false, make: @escaping () -> UIView, update: @escaping (UIView) -> Void = { _ in }) -> FormRow {
        let row = FormRow(id: id, kind: .custom(make: make, update: update))
        row.bare = bare
        return row
    }

    static func check(_ title: String, id: String? = nil, subtitle: String? = nil, icon: FormIcon? = nil, checked: Bool, action: @escaping () -> Void) -> FormRow {
        let row = FormRow(id: id ?? "check:" + title, kind: .checkmark(checked, action), title: title)
        row.subtitle = subtitle
        row.icon = icon
        return row
    }

    /** Drehendes Rad mit grauem Text („Wird geladen …“). */
    static func loading(_ text: String, id: String = "loading") -> FormRow {
        custom(id: id, make: {
            let spinner = UIActivityIndicatorView(style: .gray)
            spinner.startAnimating()
            return HStack([spinner, makeLabel(text, color: Theme.secondaryLabel, lines: 0), Spacer()], spacing: 10)
        }, update: { view in
            let spinner = (view as? UIStackView)?.arrangedSubviews.first as? UIActivityIndicatorView
            spinner?.color = Theme.secondaryLabel
            // Eine wiederverwendete Zelle hält die Animation an — sonst bleibt der Kreisel stehen.
            spinner?.startAnimating()
        })
    }

    // MARK: Verkettbare Anpassungen

    @discardableResult func disabled(_ disabled: Bool) -> FormRow { enabled = !disabled; return self }
    @discardableResult func with(_ change: (FormRow) -> Void) -> FormRow { change(self); return self }
    @discardableResult func swipe(_ actions: [FormSwipeAction]) -> FormRow { swipeActions = actions; return self }
    @discardableResult func trailingView(key: String, _ make: @escaping () -> UIView) -> FormRow { trailing = make; trailingKey = key; return self }

    var isTappable: Bool {
        guard enabled else { return false }
        switch kind {
        case .navigation, .action, .picker, .checkmark: return true
        case .custom: return onTap != nil
        default: return false
        }
    }

    /** Alles, was die Zeilenhöhe beeinflusst (Zelle wird dann neu vermessen). */
    var layoutSignature: String {
        [title, subtitle ?? "", value ?? "", trailingKey ?? ""].joined(separator: "|")
    }
}

final class FormSection {
    let id: String
    var header: String?
    var footer: String?
    var rows: [FormRow]
    /** Zeilen per Ziehgriff verschieben (Bearbeiten-Modus). */
    var onMove: ((Int, Int) -> Void)?

    init(id: String? = nil, header: String? = nil, footer: String? = nil, _ rows: [FormRow?]) {
        self.header = header
        self.footer = footer
        self.rows = rows.compactMap { $0 }
        self.id = id ?? header ?? self.rows.first?.id ?? UUID().uuidString
    }
}

// MARK: - Zelle

final class FormCell: UITableViewCell {
    private(set) var row: FormRow
    private let iconBox = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let valueLabel = UILabel()
    private let trailingHost = UIView()
    private var trailingKey: String?
    private var toggle: UISwitch?
    private var slider: UISlider?
    private var stepper: UIStepper?
    private var textField: UITextField?
    private var segmented: UISegmentedControl?
    private var customView: UIView?
    private var iconSymbol = ""

    /** Freistehende Inhalte (Kopfkarte, Vorschau): in der randlosen iOS-12-Liste seitlich einrücken. */
    static var bareInsets: UIEdgeInsets {
        if #available(iOS 13.0, *) { return .zero }
        return UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
    }

    init(row: FormRow) {
        self.row = row
        super.init(style: .default, reuseIdentifier: nil)
        build()
        update(row)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        iconBox.layer.cornerRadius = 7
        if #available(iOS 13.0, *) { iconBox.layer.cornerCurve = .continuous }
        iconBox.addSubview(iconView)
        iconView.contentMode = .center
        iconView.pin(to: iconBox)
        iconBox.size(width: 29, height: 29)

        titleLabel.font = Theme.font(.body)
        titleLabel.numberOfLines = 0
        subtitleLabel.font = Theme.font(.footnote)
        subtitleLabel.numberOfLines = 0
        valueLabel.font = Theme.font(.body)
        valueLabel.numberOfLines = 1
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        trailingHost.setContentHuggingPriority(.required, for: .horizontal)

        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 2
        let line = UIStackView(arrangedSubviews: [iconBox, texts, valueLabel, trailingHost])
        line.spacing = 12
        line.alignment = .center
        line.setCustomSpacing(8, after: texts)

        let content: UIView
        switch row.kind {
        case .custom(let make, _):
            let view = make()
            customView = view
            contentView.addSubview(view)
            view.pin(to: contentView, insets: row.bare ? FormCell.bareInsets : UIEdgeInsets(top: 11, left: 16, bottom: 11, right: 16))
            if row.bare {
                backgroundColor = .clear
                selectionStyle = .none
            }
            addLongPressIfNeeded()
            return
        case .slider(let bind, let range, _):
            let slider = UISlider()
            slider.minimumValue = Float(range.lowerBound)
            slider.maximumValue = Float(range.upperBound)
            slider.value = Float(bind.get())
            slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
            self.slider = slider
            let stack = UIStackView(arrangedSubviews: [line, slider])
            stack.axis = .vertical
            stack.spacing = 6
            content = stack
        case .textField(_, let placeholder, let keyboard, let secure):
            let field = UITextField()
            field.placeholder = placeholder
            field.keyboardType = keyboard
            field.isSecureTextEntry = secure
            field.autocorrectionType = .no
            field.autocapitalizationType = keyboard == .default ? .sentences : .none
            field.clearButtonMode = .whileEditing
            field.font = Theme.font(.body)
            field.addTarget(self, action: #selector(textChanged), for: .editingChanged)
            field.addTarget(self, action: #selector(textDone), for: .editingDidEndOnExit)
            field.size(height: 24, priority: .defaultHigh)
            textField = field
            if row.title.isEmpty {
                content = field
            } else {
                line.addArrangedSubview(field)
                field.setContentHuggingPriority(.defaultLow, for: .horizontal)
                titleLabel.setContentHuggingPriority(.required, for: .horizontal)
                content = line
            }
        case .segmented(let options, _):
            let control = UISegmentedControl(items: options)
            control.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
            segmented = control
            content = control
        default:
            content = line
        }
        contentView.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 11),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -11),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])

        switch row.kind {
        case .toggle:
            let toggle = UISwitch()
            toggle.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
            self.toggle = toggle
            accessoryView = toggle
        case .stepper(_, let range, let step):
            let stepper = UIStepper()
            stepper.minimumValue = range.lowerBound
            stepper.maximumValue = range.upperBound
            stepper.stepValue = step
            stepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)
            self.stepper = stepper
            accessoryView = stepper
        default:
            break
        }
        addLongPressIfNeeded()
    }

    private func addLongPressIfNeeded() {
        guard row.onLongPress != nil else { return }
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:))))
    }

    func update(_ row: FormRow) {
        self.row = row
        backgroundColor = row.bare ? .clear : Theme.groupedCell
        let enabledAlpha: CGFloat = row.enabled ? 1 : 0.4

        if let icon = row.icon {
            iconBox.isHidden = false
            iconBox.backgroundColor = icon.color
            iconBox.layer.borderWidth = icon.border ? 0.5 : 0
            iconBox.layer.borderColor = Theme.label.withAlphaComponent(0.25).cgColor
            if icon.symbol != iconSymbol {
                iconSymbol = icon.symbol
                iconView.image = icon.color == .clear ? Icon.image(icon.symbol, size: 17) : Icon.image(icon.symbol, size: 14, weight: .semibold)
            }
            iconView.tintColor = icon.foreground
        } else {
            iconBox.isHidden = true
        }

        titleLabel.text = row.title
        titleLabel.isHidden = row.title.isEmpty
        titleLabel.font = row.titleFont ?? Theme.font(.body)
        titleLabel.numberOfLines = row.titleLines
        switch row.kind {
        case .action:
            titleLabel.textColor = row.role == .normal ? Theme.tint : (row.titleColor ?? Theme.label)
        default:
            titleLabel.textColor = row.titleColor ?? Theme.label
        }
        titleLabel.alpha = enabledAlpha
        subtitleLabel.text = row.subtitle
        subtitleLabel.isHidden = row.subtitle?.isEmpty ?? true
        subtitleLabel.textColor = row.subtitleColor ?? Theme.secondaryLabel
        subtitleLabel.font = row.subtitleFont ?? Theme.font(.footnote)
        subtitleLabel.numberOfLines = row.subtitleLines
        subtitleLabel.alpha = enabledAlpha
        valueLabel.text = row.value
        valueLabel.isHidden = row.value == nil
        valueLabel.textColor = Theme.secondaryLabel
        valueLabel.font = Theme.font(.body).monospacedDigits

        if row.trailingKey != trailingKey {
            trailingKey = row.trailingKey
            trailingHost.subviews.forEach { $0.removeFromSuperview() }
            if let make = row.trailing {
                let view = make()
                trailingHost.addSubview(view)
                view.pin(to: trailingHost)
            }
        }
        trailingHost.isHidden = row.trailing == nil

        selectionStyle = row.isTappable ? .default : .none
        if let accessory = row.accessory {
            accessoryType = accessory
        } else {
            switch row.kind {
            case .navigation, .picker: accessoryType = .disclosureIndicator
            case .checkmark(let checked, _): accessoryType = checked ? .checkmark : .none
            default: accessoryType = .none
            }
        }
        tintColor = Theme.tint

        switch row.kind {
        case .toggle(let bind):
            if toggle?.isOn != bind.get() { toggle?.setOn(bind.get(), animated: window != nil) }
            toggle?.onTintColor = Theme.tint
            toggle?.isEnabled = row.enabled
        case .slider(let bind, _, _):
            if let slider = slider, !slider.isTracking { slider.value = Float(bind.get()) }
            slider?.minimumTrackTintColor = Theme.tint
            slider?.isEnabled = row.enabled
        case .stepper(let bind, _, _):
            stepper?.value = bind.get()
            stepper?.tintColor = Theme.tint
            stepper?.isEnabled = row.enabled
        case .textField(let bind, _, _, _):
            if let field = textField, !field.isFirstResponder { field.text = bind.get() }
            textField?.textColor = Theme.label
            textField?.keyboardAppearance = Theme.isDark ? .dark : .light
            textField?.isEnabled = row.enabled
        case .segmented(_, let bind):
            segmented?.selectedSegmentIndex = bind.get()
            segmented?.tintColor = Theme.tint
            segmented?.isEnabled = row.enabled
        case .custom(_, let update):
            if let view = customView { update(view) }
        default:
            break
        }
    }

    @objc private func toggleChanged() {
        if case .toggle(let bind) = row.kind, let toggle = toggle { bind.set(toggle.isOn) }
    }

    @objc private func sliderChanged() {
        guard case .slider(let bind, _, let step) = row.kind, let slider = slider else { return }
        var value = Double(slider.value)
        if let step = step, step > 0 { value = (value / step).rounded() * step }
        bind.set(value)
    }

    @objc private func stepperChanged() {
        if case .stepper(let bind, _, _) = row.kind, let stepper = stepper { bind.set(stepper.value) }
    }

    @objc private func textChanged() {
        if case .textField(let bind, _, _, _) = row.kind, let field = textField { bind.set(field.text ?? "") }
    }

    @objc private func textDone() { textField?.resignFirstResponder() }

    @objc private func segmentChanged() {
        if case .segmented(_, let bind) = row.kind, let control = segmented { bind.set(control.selectedSegmentIndex) }
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began { row.onLongPress?() }
    }

    func focusTextField() { textField?.becomeFirstResponder() }
}

// MARK: - Formular

/**
 * Formular wie SwiftUI `Form`: Abschnitte werden bei jeder Änderung (`@Live`) neu aufgebaut; gleiche
 * Zeilen-IDs behalten ihre Zelle (Schalter, Regler und Textfelder werden nicht unterbrochen).
 */
class FormViewController: UITableViewController {
    private var sections: [FormSection] = []
    private var cells: [String: FormCell] = [:]
    private var signatures: [String: String] = [:]
    private var headerViews: [Int: FormHeaderFooter] = [:]
    private var footerViews: [Int: FormHeaderFooter] = [:]
    private var builder: ((FormViewController) -> [FormSection])?
    /** Zeigt „Fertig“ rechts oben (für Blätter). */
    var showsDoneButton = false
    /** false = nie „Fertig“ ergänzen (Blatt hat eigene Knöpfe). */
    var doneButtonAllowed = true
    var onDone: (() -> Void)?
    var plainStyle = false

    init(title: String? = nil, plain: Bool = false, build: ((FormViewController) -> [FormSection])? = nil) {
        builder = build
        plainStyle = plain
        super.init(style: plain ? .plain : FormViewController.groupedStyle)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError() }

    /** Eingerückte Liste wie SwiftUI `Form` (ab iOS 13); iOS 12 kennt nur die randlose. */
    static var groupedStyle: UITableView.Style {
        if #available(iOS 13.0, *) { return .insetGrouped }
        return .grouped
    }

    /** Unterklassen überschreiben dies oder übergeben `build`. */
    func makeSections() -> [FormSection] {
        builder?(self) ?? []
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.estimatedRowHeight = 50
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedSectionHeaderHeight = 30
        tableView.estimatedSectionFooterHeight = 30
        tableView.sectionHeaderHeight = UITableView.automaticDimension
        tableView.sectionFooterHeight = UITableView.automaticDimension
        tableView.keyboardDismissMode = .onDrag
        if showsDoneButton && doneButtonAllowed && navigationItem.rightBarButtonItem == nil {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Fertig"), style: .done, target: self, action: #selector(doneTapped))
        }
        Changes.observe(self) { [weak self] in self?.reload() }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
        applyTheme()
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func doneTapped() {
        view.endEditing(true)
        if let onDone = onDone { onDone() } else { dismiss(animated: true) }
    }

    @objc private func themeChanged() {
        applyTheme()
        for cell in cells.values { cell.update(cell.row) }
        tableView.reloadData()
    }

    func applyTheme() {
        tableView.backgroundColor = plainStyle ? Theme.background : Theme.groupedBackground
        tableView.separatorColor = Theme.separator
        tableView.tintColor = Theme.tint
        tableView.indicatorStyle = Theme.isDark ? .white : .default
    }

    /** Neu aufbauen; gleiche Struktur → Zellen nur aktualisieren. */
    func reload() {
        guard isViewLoaded else { return }
        let new = makeSections()
        let oldIds = sections.map { $0.id + ":" + $0.rows.map(\.id).joined(separator: ",") }
        let newIds = new.map { $0.id + ":" + $0.rows.map(\.id).joined(separator: ",") }
        let headersChanged = zip(sections, new).contains { $0.header != $1.header || $0.footer != $1.footer }
        // Kopf/Fuß neu da oder weg: dafür gibt es noch keine Ansicht → wie eine neue Struktur behandeln.
        let headerPresenceChanged = zip(sections, new).contains {
            ($0.header == nil) != ($1.header == nil) || ($0.footer == nil) != ($1.footer == nil)
        }
        sections = new
        let editing = new.contains { $0.onMove != nil }
        if tableView.isEditing != editing { tableView.setEditing(editing, animated: false) }

        if oldIds != newIds || headerPresenceChanged {
            let ids = Set(new.flatMap { $0.rows.map(\.id) })
            cells = cells.filter { ids.contains($0.key) }
            for row in new.flatMap({ $0.rows }) {
                if let cell = cells[row.id] { cell.update(row) }
                signatures[row.id] = row.layoutSignature
            }
            headerViews.removeAll()
            footerViews.removeAll()
            tableView.reloadData()
            return
        }
        var needsLayout = headersChanged
        for row in new.flatMap({ $0.rows }) {
            if let cell = cells[row.id] { cell.update(row) }
            if signatures[row.id] != row.layoutSignature {
                signatures[row.id] = row.layoutSignature
                needsLayout = true
            }
        }
        if headersChanged {
            for (index, section) in new.enumerated() {
                headerViews[index]?.text = plainStyle ? section.header : section.header?.uppercased()
                footerViews[index]?.text = section.footer
            }
        }
        if needsLayout {
            UIView.performWithoutAnimation {
                tableView.beginUpdates()
                tableView.endUpdates()
            }
        }
    }

    func cell(for row: FormRow) -> FormCell {
        if let cell = cells[row.id] {
            cell.update(row)
            return cell
        }
        let cell = FormCell(row: row)
        cells[row.id] = cell
        return cell
    }

    func row(at indexPath: IndexPath) -> FormRow? {
        guard sections.indices.contains(indexPath.section), sections[indexPath.section].rows.indices.contains(indexPath.row) else { return nil }
        return sections[indexPath.section].rows[indexPath.row]
    }

    /** Textfeld der Zeile [id] fokussieren. */
    func focus(rowId: String) {
        cells[rowId]?.focusTextField()
    }

    // MARK: Tabelle

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let row = row(at: indexPath) else { return UITableViewCell() }
        return cell(for: row)
    }

    override func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard let text = sections[section].header else { return nil }
        let view = headerViews[section] ?? FormHeaderFooter(header: true)
        view.text = plainStyle ? text : text.uppercased()
        headerViews[section] = view
        return view
    }

    override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard let text = sections[section].footer else { return nil }
        let view = footerViews[section] ?? FormHeaderFooter(header: false)
        view.text = text
        footerViews[section] = view
        return view
    }

    override func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if sections[section].header != nil { return UITableView.automaticDimension }
        return plainStyle ? 0 : (section == 0 ? 18 : 9)
    }

    override func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        if sections[section].footer != nil { return UITableView.automaticDimension }
        return plainStyle ? 0 : 9
    }

    override func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
        row(at: indexPath)?.isTappable ?? false
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let row = row(at: indexPath), row.enabled else { return }
        if let onTap = row.onTap {
            onTap()
            return
        }
        switch row.kind {
        case .navigation(let destination):
            if let controller = destination() { navigationController?.pushViewController(controller, animated: true) }
        case .action(let action):
            action()
        case .checkmark(_, let action):
            action()
        case .picker(let options, let selection, let footer):
            let list = SelectionViewController(title: row.title, options: options, selection: selection, footer: footer)
            navigationController?.pushViewController(list, animated: true)
        default:
            break
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let row = row(at: indexPath), !row.swipeActions.isEmpty else { return nil }
        return UISwipeActionsConfiguration(actions: row.swipeActions.map(contextual))
    }

    override func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let row = row(at: indexPath), !row.leadingSwipeActions.isEmpty else { return nil }
        return UISwipeActionsConfiguration(actions: row.leadingSwipeActions.map(contextual))
    }

    private func contextual(_ action: FormSwipeAction) -> UIContextualAction {
        let item = UIContextualAction(style: action.destructive ? .destructive : .normal, title: action.title) { _, _, done in
            action.handler()
            done(true)
        }
        item.backgroundColor = action.color
        return item
    }

    override func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        guard let row = row(at: indexPath) else { return .none }
        if tableView.isEditing { return row.swipeActions.contains { $0.destructive } ? .delete : .none }
        return row.swipeActions.isEmpty ? .none : .delete
    }

    override func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool {
        tableView.isEditing && (row(at: indexPath)?.swipeActions.contains { $0.destructive } ?? false)
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        if editingStyle == .delete, let action = row(at: indexPath)?.swipeActions.first(where: { $0.destructive }) {
            action.handler()
        }
    }

    override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        sections[indexPath.section].onMove != nil
    }

    override func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt source: IndexPath, toProposedIndexPath proposed: IndexPath) -> IndexPath {
        guard proposed.section == source.section else {
            return IndexPath(row: proposed.section < source.section ? 0 : sections[source.section].rows.count - 1, section: source.section)
        }
        return proposed
    }

    override func tableView(_ tableView: UITableView, moveRowAt source: IndexPath, to destination: IndexPath) {
        let section = sections[source.section]
        let row = section.rows.remove(at: source.row)
        section.rows.insert(row, at: destination.row)
        section.onMove?(source.row, destination.row)
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if let row = row(at: indexPath), !row.bare { cell.backgroundColor = Theme.groupedCell }
    }
}

/** Abschnitts-Kopf/-Fuß mit mehrzeiligem Text. */
final class FormHeaderFooter: UIView {
    private let label = UILabel()
    private let isHeader: Bool

    var text: String? {
        get { label.text }
        set { label.text = newValue }
    }

    init(header: Bool) {
        isHeader = header
        super.init(frame: .zero)
        label.numberOfLines = 0
        label.font = Theme.font(header ? .footnote : .footnote)
        label.textColor = Theme.secondaryLabel
        addSubview(label)
        label.pin(to: self, insets: header ? UIEdgeInsets(top: 16, left: 20, bottom: 6, right: 20) : UIEdgeInsets(top: 6, left: 20, bottom: 10, right: 20))
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func themeChanged() { label.textColor = Theme.secondaryLabel }
}

/** Auswahlliste eines Pickers (Häkchen). */
final class SelectionViewController: FormViewController {
    private let options: [(title: String, value: AnyHashable)]
    private let selection: Bind<AnyHashable>
    private let footerText: String?

    init(title: String, options: [(title: String, value: AnyHashable)], selection: Bind<AnyHashable>, footer: String?) {
        self.options = options
        self.selection = selection
        footerText = footer
        super.init(title: title)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let current = selection.get()
        return [FormSection(id: "options", footer: footerText, options.enumerated().map { index, option in
            FormRow.check(option.title, id: "option:\(index)", checked: option.value == current) { [weak self] in
                self?.selection.set(option.value)
                self?.reload()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.navigationController?.popViewController(animated: true) }
            }
        })]
    }
}
