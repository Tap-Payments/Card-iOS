//
//  CallbackListView.swift
//  TapCardCheckoutExample
//
//  The content of the Callbacks box: one row per callback, newest first.
//

import UIKit

final class CallbackListView: UIStackView {

    /// Called when a row's View JSON or See more is tapped
    var onOpen: ((CallbackEntry) -> Void)?

    private let placeholderLabel = UILabel()

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 12
        placeholderLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        placeholderLabel.numberOfLines = 0
        addArrangedSubview(placeholderLabel)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Removes every row and shows the placeholder instead
    func reset(placeholder: String) {
        arrangedSubviews.filter { $0 !== placeholderLabel }.forEach { $0.removeFromSuperview() }
        placeholderLabel.text = placeholder
        placeholderLabel.isHidden = false
    }

    func add(_ entry: CallbackEntry) {
        if placeholderLabel.isHidden { insertArrangedSubview(separator(), at: 0) }
        placeholderLabel.isHidden = true
        insertArrangedSubview(row(for: entry), at: 0)
    }

    private func row(for entry: CallbackEntry) -> UIView {
        // The spacer keeps the badge as wide as its text
        let header = UIStackView(arrangedSubviews: [CallbackBadge(entry: entry), UIView()])

        let row = UIStackView(arrangedSubviews: [header])
        row.axis = .vertical
        row.spacing = 6
        if entry.kind != .none {
            let preview = UILabel()
            preview.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            preview.numberOfLines = 3
            preview.text = entry.preview
            row.addArrangedSubview(preview)
        }
        if let title = entry.openTitle {
            let open = UIButton(type: .system, primaryAction: UIAction(title: title) { [weak self] _ in self?.onOpen?(entry) })
            open.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
            open.contentHorizontalAlignment = .leading
            open.accessibilityLabel = "\(title), \(entry.name)"
            row.addArrangedSubview(open)
        }
        return row
    }

    private func separator() -> UIView {
        let line = UIView()
        line.backgroundColor = .separator
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return line
    }
}

/// The callback's name on a coloured pill
final class CallbackBadge: UIView {
    init(entry: CallbackEntry) {
        super.init(frame: .zero)
        let colors = Self.colors(for: entry.tone)
        backgroundColor = colors.background
        layer.cornerRadius = 11
        let label = UILabel()
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = colors.text
        label.text = entry.name
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func colors(for tone: CallbackEntry.Tone) -> (background: UIColor, text: UIColor) {
        switch tone {
        case .success: return (color(0xDCFCE7, dark: 0x14532D), color(0x166534, dark: 0xBBF7D0))
        case .error: return (color(0xFEE2E2, dark: 0x7F1D1D), color(0x991B1B, dark: 0xFECACA))
        case .warning: return (color(0xFEF3C7, dark: 0x78350F), color(0x92400E, dark: 0xFDE68A))
        case .info: return (color(0xDBEAFE, dark: 0x1E3A8A), color(0x1E40AF, dark: 0xBFDBFE))
        case .action: return (color(0xF3E8FF, dark: 0x581C87), color(0x6B21A8, dark: 0xE9D5FF))
        case .neutral: return (color(0xE5E7EB, dark: 0x374151), color(0x374151, dark: 0xE5E7EB))
        }
    }

    private static func color(_ light: Int, dark: Int) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}
