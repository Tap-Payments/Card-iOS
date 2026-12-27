//
//  CardPlaygroundViewController.swift
//  TapCardCheckoutExample
//
//  The example's main screen, laid out like Card-Android's: the card form, quick toggles for the
//  values people change most, a Tokenize button, every callback as it arrives and the
//  configuration being sent. Configure opens every other option.
//

import UIKit
import Card_iOS

final class CardPlaygroundViewController: UIViewController {

    // MARK: - State

    private var config: [String: Any] = TapCardSDKExample.defaultConfiguration()
    private var cardNumber = ""
    private var cardExpiry = ""
    /// "device", "light" or "dark": device follows the phone's appearance
    private var themeChoice = "device"
    private var callbacks: [CallbackEntry] = []

    // MARK: - Views

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let configureButton = UIButton(type: .system)
    private let cardView = TapCardView()
    private let cvvChip = UIButton(type: .system)
    private let cardHolderChip = UIButton(type: .system)
    private let monochromeChip = UIButton(type: .system)
    private let arabicChip = UIButton(type: .system)
    private let themeControl = UISegmentedControl(items: ["Device", "Light", "Dark"])
    private let tokenizeButton = UIButton(type: .system)
    private let callbackCountLabel = UILabel()
    private let callbackList = CallbackListView()
    private let configurationLabel = UILabel()

    private let accent = UIColor(red: 0.20, green: 0.38, blue: 1.0, alpha: 1)

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        #if DEBUG
        // Started with -cardSelfTest: run every card flow instead of this screen
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-cardSelfTest") || arguments.contains("-cardSelfTestOnly") {
            DispatchQueue.main.async {
                self.navigationController?.pushViewController(CardFlowSelfTestViewController(), animated: false)
            }
            return
        }
        #endif
        view.backgroundColor = .systemGroupedBackground
        navigationController?.setNavigationBarHidden(true, animated: false)
        buildLayout()
        readToggles()
        loadCard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: - Layout

    private func buildLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 16
        view.addSubview(scrollView)
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
        ])

        // Header: title, status line, Configure
        titleLabel.text = "Tap Card SDK"
        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        statusLabel.font = .systemFont(ofSize: 15)
        statusLabel.textColor = .secondaryLabel
        var configure = UIButton.Configuration.plain()
        configure.image = UIImage(systemName: "gearshape.fill")
        configure.imagePadding = 6
        configure.title = "Configure"
        configure.baseForegroundColor = accent
        configureButton.configuration = configure
        configureButton.addTarget(self, action: #selector(openConfiguration), for: .touchUpInside)
        configureButton.menu = moreMenu()
        let titles = UIStackView(arrangedSubviews: [titleLabel, statusLabel])
        titles.axis = .vertical
        titles.spacing = 4
        let header = UIStackView(arrangedSubviews: [titles, configureButton])
        header.alignment = .center
        stack.addArrangedSubview(header)

        // The card form, which sizes itself
        stack.addArrangedSubview(cardView)

        // Quick toggles
        configureChip(cvvChip, title: "CVV")
        configureChip(cardHolderChip, title: "Card holder")
        configureChip(monochromeChip, title: "Monochrome")
        configureChip(arabicChip, title: "Arabic")
        let chipsTop = UIStackView(arrangedSubviews: [cvvChip, cardHolderChip, UIView()])
        chipsTop.spacing = 10
        let chipsBottom = UIStackView(arrangedSubviews: [monochromeChip, arabicChip, UIView()])
        chipsBottom.spacing = 10
        let chips = UIStackView(arrangedSubviews: [chipsTop, chipsBottom])
        chips.axis = .vertical
        chips.spacing = 10
        stack.addArrangedSubview(chips)

        themeControl.selectedSegmentIndex = 0
        themeControl.selectedSegmentTintColor = accent.withAlphaComponent(0.25)
        themeControl.addTarget(self, action: #selector(themeChanged), for: .valueChanged)
        themeControl.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(themeControl)

        var tokenizeStyle = UIButton.Configuration.filled()
        tokenizeStyle.title = "Tokenize"
        tokenizeStyle.baseBackgroundColor = accent
        tokenizeStyle.cornerStyle = .large
        tokenizeStyle.attributedTitle = AttributedString("Tokenize", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 18, weight: .semibold)]))
        tokenizeButton.configuration = tokenizeStyle
        tokenizeButton.isEnabled = false
        tokenizeButton.heightAnchor.constraint(equalToConstant: 52).isActive = true
        tokenizeButton.addTarget(self, action: #selector(tokenize), for: .touchUpInside)
        stack.addArrangedSubview(tokenizeButton)

        // Callbacks
        callbackCountLabel.font = .systemFont(ofSize: 15)
        callbackCountLabel.textColor = .secondaryLabel
        callbackList.onOpen = { [weak self] entry in
            self?.present(UINavigationController(rootViewController: CallbackResponseViewController(entry: entry)), animated: true)
        }
        let clear = UIButton(type: .system)
        clear.setTitle("Clear", for: .normal)
        clear.addTarget(self, action: #selector(clearCallbacks), for: .touchUpInside)
        stack.addArrangedSubview(section(title: "Callbacks", trailing: [callbackCountLabel, clear], body: callbackList))

        // Configuration being sent
        configurationLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        configurationLabel.numberOfLines = 0
        let copy = UIButton(type: .system)
        copy.setTitle("Copy", for: .normal)
        copy.tintColor = accent
        copy.addTarget(self, action: #selector(copyConfiguration), for: .touchUpInside)
        stack.addArrangedSubview(section(title: "Configuration", trailing: [copy], body: configurationLabel))
    }

    /// A rounded card with a title row and a grey box for its content, like the Android example
    private func section(title: String, trailing: [UIView], body: UIView) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        let row = UIStackView(arrangedSubviews: [titleLabel, UIView()] + trailing)
        row.spacing = 10
        row.alignment = .center

        let box = UIView()
        box.backgroundColor = .tertiarySystemGroupedBackground
        box.layer.cornerRadius = 12
        body.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
            body.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            body.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            body.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
        ])

        let inner = UIStackView(arrangedSubviews: [row, box])
        inner.axis = .vertical
        inner.spacing = 12
        inner.translatesAutoresizingMaskIntoConstraints = false
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 24
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.separator.cgColor
        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
        return card
    }

    private func configureChip(_ chip: UIButton, title: String) {
        chip.changesSelectionAsPrimaryAction = true
        chip.configurationUpdateHandler = { [weak self] button in
            var configuration = UIButton.Configuration.bordered()
            configuration.title = title
            configuration.cornerStyle = .capsule
            configuration.image = button.isSelected ? UIImage(systemName: "checkmark") : nil
            configuration.imagePadding = 6
            configuration.baseForegroundColor = .label
            configuration.baseBackgroundColor = .secondarySystemGroupedBackground
            configuration.imageColorTransformer = UIConfigurationColorTransformer { _ in self?.accent ?? .systemBlue }
            configuration.background.strokeColor = .separator
            configuration.background.strokeWidth = 1
            button.configuration = configuration
        }
        chip.addTarget(self, action: #selector(chipChanged), for: .valueChanged)
    }

    /// Extras that don't need a toggle of their own
    private func moreMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(title: "All options", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in self?.openConfiguration() },
            UIAction(title: "Preloaded card screen", image: UIImage(systemName: "bolt")) { [weak self] _ in self?.openPreloadedScreen() },
            UIAction(title: "Copy callbacks", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
                UIPasteboard.general.string = self?.callbacks.map(\.line).joined(separator: "\n\n")
            },
        ])
    }

    // MARK: - Configuration

    private func value(at path: [String]) -> Any? {
        var node: Any? = config
        for key in path { node = (node as? [String: Any])?[key] }
        return node
    }

    private func set(_ value: Any, at path: [String]) {
        func write(_ dict: [String: Any], _ path: ArraySlice<String>) -> [String: Any] {
            var dict = dict
            guard let first = path.first else { return dict }
            if path.count == 1 {
                dict[first] = value
            } else {
                dict[first] = write(dict[first] as? [String: Any] ?? [:], path.dropFirst())
            }
            return dict
        }
        config = write(config, path[...])
    }

    /// Puts the toggles in step with the configuration
    private func readToggles() {
        cvvChip.isSelected = value(at: ["fieldVisibility", "card", "cvv"]) as? Bool ?? false
        cardHolderChip.isSelected = value(at: ["fieldVisibility", "card", "cardHolder"]) as? Bool ?? true
        monochromeChip.isSelected = (value(at: ["interface", "colorStyle"]) as? String) == "monochrome"
        arabicChip.isSelected = (value(at: ["interface", "locale"]) as? String) == "ar"
    }

    /// The theme the card form gets: the phone's own appearance when "device" is chosen
    private var effectiveTheme: String {
        switch themeChoice {
        case "light", "dark": return themeChoice
        default: return traitCollection.userInterfaceStyle == .dark ? "dark" : "light"
        }
    }

    private func loadCard() {
        set(effectiveTheme, at: ["interface", "theme"])
        let locale = value(at: ["interface", "locale"]) as? String ?? "en"
        let currency = value(at: ["order", "currency"]) as? String ?? ""
        let amount = value(at: ["order", "amount"]).map { "\($0)" } ?? ""
        // A blue dot, then theme, locale and amount, like the Android example
        let status = NSMutableAttributedString(string: "●  ", attributes: [.foregroundColor: accent])
        status.append(NSAttributedString(string: "\(effectiveTheme)  ·  \(locale)  ·  \(currency) \(amount)",
                                         attributes: [.foregroundColor: UIColor.secondaryLabel]))
        statusLabel.attributedText = status
        renderConfiguration()
        resetCallbacks(placeholder: "Waiting for the card form to load.")
        tokenizeButton.isEnabled = false
        cardView.initTapCardSDK(configDict: config, delegate: self, presentScannerIn: self,
                                cardNumber: cardNumber, cardExpiry: cardExpiry)
        // For Configure > Preloaded card screen
        TapCardView.preload(configDict: config)
    }

    private func renderConfiguration() {
        guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) else { return }
        configurationLabel.text = String(data: data, encoding: .utf8)
    }

    private func resetCallbacks(placeholder: String) {
        callbacks = []
        callbackList.reset(placeholder: placeholder)
        callbackCountLabel.text = "0 received"
    }

    private func log(_ name: String, _ data: String = "") {
        let entry = CallbackEntry(name: name, data: data)
        callbacks.append(entry)
        callbackList.add(entry)
        callbackCountLabel.text = "\(callbacks.count) received"
    }

    // MARK: - Actions

    @objc private func chipChanged(_ chip: UIButton) {
        switch chip {
        case cvvChip: set(chip.isSelected, at: ["fieldVisibility", "card", "cvv"])
        case cardHolderChip: set(chip.isSelected, at: ["fieldVisibility", "card", "cardHolder"])
        case monochromeChip: set(chip.isSelected ? "monochrome" : "colored", at: ["interface", "colorStyle"])
        case arabicChip: set(chip.isSelected ? "ar" : "en", at: ["interface", "locale"])
        default: return
        }
        loadCard()
    }

    @objc private func themeChanged() {
        themeChoice = ["device", "light", "dark"][themeControl.selectedSegmentIndex]
        // The whole screen follows, like the Android example
        view.window?.overrideUserInterfaceStyle = [.unspecified, .light, .dark][themeControl.selectedSegmentIndex]
        loadCard()
    }

    @objc private func tokenize() {
        tokenizeButton.isEnabled = false
        cardView.generateTapToken()
    }

    @objc private func clearCallbacks() {
        resetCallbacks(placeholder: "No callbacks yet.")
    }

    @objc private func copyConfiguration() {
        UIPasteboard.general.string = configurationLabel.text
    }

    @objc private func openConfiguration() {
        guard let settings = UIStoryboard(name: "Main", bundle: nil)
            .instantiateViewController(withIdentifier: "CardSettingsViewController") as? CardSettingsViewController else { return }
        settings.config = config
        settings.delegate = self
        navigationController?.setNavigationBarHidden(false, animated: true)
        navigationController?.pushViewController(settings, animated: true)
    }

    private func openPreloadedScreen() {
        let screen = PreloadedCardScreen(configuration: config)
        screen.onLeave = { [weak self] in
            guard let self else { return }
            TapCardView.preload(configDict: self.config)
        }
        navigationController?.setNavigationBarHidden(false, animated: true)
        navigationController?.pushViewController(screen, animated: true)
    }
}

// MARK: - Configure screen

extension CardPlaygroundViewController: CardSettingsViewControllerDelegate {
    func updateConfig(config: [String: Any], cardNumber: String, cardExpiry: String) {
        self.config = config
        self.cardNumber = cardNumber
        self.cardExpiry = cardExpiry
        readToggles()
        loadCard()
    }
}

// MARK: - Card callbacks

extension CardPlaygroundViewController: TapCardViewDelegate {
    func onReady() { log("onReady") }
    func onFocus() { log("onFocus") }
    func onBinIdentification(data: String) { log("onBinIdentification", data) }
    func onInvalidInput(invalid: Bool) {
        tokenizeButton.isEnabled = !invalid
        log("onInvalidInput", "\(invalid)")
    }
    func onSuccess(data: String) { log("onSuccess", data) }
    func onError(data: String) {
        log("onError", data)
        tokenizeButton.isEnabled = true
    }
    func onCanceled() { log("onCanceled") }
    func onScannerClick() { log("onScannerClick") }
    func onThreeDSRedirect(data: String) { log("onThreeDSRedirect", data) }
    func onChangeSaveCard(enabled: Bool) { log("onChangeSaveCard", "\(enabled)") }
    func onHeightChange(height: Double) { }
}
