//
//  CallbackResponseViewController.swift
//  TapCardCheckoutExample
//
//  Everything one callback sent, opened from View JSON or See more in the Callbacks box.
//

import UIKit

final class CallbackResponseViewController: UIViewController {

    private let entry: CallbackEntry

    init(entry: CallbackEntry) {
        self.entry = entry
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Response"
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Close", primaryAction: UIAction(title: "Close") { [weak self] _ in
            self?.dismiss(animated: true)
        })
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Copy", style: .plain, target: self, action: #selector(copyBody))

        let badge = CallbackBadge(entry: entry)
        badge.translatesAutoresizingMaskIntoConstraints = false

        // A text view so part of the response can be selected
        let text = UITextView()
        text.isEditable = false
        text.alwaysBounceVertical = true
        text.backgroundColor = .clear
        text.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        text.textColor = .label
        text.textContainerInset = UIEdgeInsets(top: 8, left: 13, bottom: 24, right: 13)
        text.text = entry.body
        text.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(badge)
        view.addSubview(text)
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            badge.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 16),
            badge.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 18),
            text.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 8),
            text.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            text.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            text.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    @objc private func copyBody(_ button: UIBarButtonItem) {
        UIPasteboard.general.string = entry.body
        button.title = "Copied"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { button.title = "Copy" }
    }
}
