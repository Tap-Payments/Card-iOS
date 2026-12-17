//
//  TapScannerViewController.swift
//  TapCardCheckOutKit
//
//  Created by Osama Rabie on 10/09/2023.
//
//  The card scanner: the back camera in a card-shaped frame, read on device by CardlensKit.
//
//  CardlensCameraView reads the text in the frame, a few times a second, and CardScanner decides
//  when enough frames agree on the card. The corners light up as the scanner finds a card and
//  reads its number. Once it has the card, the number, name and expiry are drawn over the camera
//  for a second, with a success tap, so the payer sees what was read, and then the card goes to
//  the delegate, which fills the card form with it.
//
//  Only the frame is camera: the camera reads what the payer sees, so text around the card is
//  not read. The screen has no words on it, so it needs no translating.

import UIKit
import AVFoundation
import CardlensKit
import SharedDataModels_iOS

/// A protocol to listen to the events fired from the full screen controllr
internal protocol TapScannerViewControllerDelegate {
    /// A card scanned
    /// - Parameter with card: The tap card fetcehd from the scanner
    /// - Parameter and scanner: The scanner view controller
    func cardScanned(with card:TapCard, and scanner:TapScannerViewController)
}

/// A view controller that displays the camera feed + the card scanner within the middle of the screen
internal class TapScannerViewController: UIViewController {
    /// A protocol to listen to the events fired from the full screen controllr
    var delegate:TapScannerViewControllerDelegate?

    /// The width over the height of a payment card (ISO/IEC 7810 ID-1)
    private static let cardAspectRatio:CGFloat = 1.586
    /// How far the frame sits in from the screen's sides
    private static let frameMargin:CGFloat = 16
    private static let frameCornerRadius:CGFloat = 16
    /// The corner brackets: how far in from the frame's edge, how long each arm is, and how thick
    private static let bracketInset:CGFloat = 12
    private static let bracketArm:CGFloat = 28
    private static let bracketStroke:CGFloat = 3
    /// One pass of the line sweeping the frame, top to bottom
    private static let sweepDuration:TimeInterval = 1.6
    /// How long the read card takes to fade in over the camera
    private static let capturedFadeDuration:TimeInterval = 0.2

    /// The camera, inside the frame, reading what it sees
    private let camera = CardlensCameraView(frame: .zero)
    /// Counts what each frame read, and says when the card is settled
    private let scanner = CardScanner()
    /// The corner brackets, drawn over the camera
    private let brackets = CAShapeLayer()
    /// The line sweeping the frame while it scans
    private let sweepLine = UIView()
    /// The read card, drawn over the camera before it is handed on
    private let capturedView = UIView()
    private let closeButton = UIButton(type: .close)
    private let torchButton = UIButton(type: .system)
    private let haptic = UINotificationFeedbackGenerator()
    /// Waits out the moment the read card is shown, before handing it on
    private var handoff:DispatchWorkItem?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Lets us hear about the payer swiping the scanner away, which ios does not report otherwise
        presentationController?.delegate = self
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark

        camera.translatesAutoresizingMaskIntoConstraints = false
        camera.layer.cornerRadius = Self.frameCornerRadius
        camera.layer.cornerCurve = .continuous
        camera.clipsToBounds = true
        view.addSubview(camera)

        brackets.fillColor = UIColor.clear.cgColor
        brackets.lineWidth = Self.bracketStroke
        brackets.lineCap = .round
        brackets.lineJoin = .round
        camera.layer.addSublayer(brackets)

        sweepLine.backgroundColor = UIColor.white.withAlphaComponent(0.7)
        sweepLine.isUserInteractionEnabled = false
        camera.addSubview(sweepLine)

        capturedView.translatesAutoresizingMaskIntoConstraints = false
        capturedView.isHidden = true
        camera.addSubview(capturedView)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        view.addSubview(closeButton)

        torchButton.translatesAutoresizingMaskIntoConstraints = false
        torchButton.tintColor = .white
        torchButton.addTarget(self, action: #selector(torchTapped), for: .touchUpInside)
        // Only a camera with a torch gets the button
        torchButton.isHidden = !(AVCaptureDevice.default(for: .video)?.hasTorch ?? false)
        view.addSubview(torchButton)

        NSLayoutConstraint.activate([
            camera.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: Self.frameMargin),
            camera.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -Self.frameMargin),
            camera.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            camera.heightAnchor.constraint(equalTo: camera.widthAnchor, multiplier: 1 / Self.cardAspectRatio),

            capturedView.topAnchor.constraint(equalTo: camera.topAnchor),
            capturedView.bottomAnchor.constraint(equalTo: camera.bottomAnchor),
            capturedView.leadingAnchor.constraint(equalTo: camera.leadingAnchor),
            capturedView.trailingAnchor.constraint(equalTo: camera.trailingAnchor),

            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            closeButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),

            torchButton.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            torchButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            torchButton.widthAnchor.constraint(equalToConstant: 44),
            torchButton.heightAnchor.constraint(equalToConstant: 44),
        ])

        updateTorchButton()
        showPhase(.searching)

        camera.onFrameRead = { [weak self] frame in
            self?.read(frame)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        brackets.frame = camera.bounds
        brackets.path = bracketsPath(in: camera.bounds.insetBy(dx: Self.bracketInset, dy: Self.bracketInset))
        if sweepLine.layer.animation(forKey: "sweep") == nil {
            sweepLine.frame = CGRect(x: Self.bracketInset, y: Self.bracketInset,
                                     width: camera.bounds.width - Self.bracketInset * 2, height: 2)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        haptic.prepare()
        startSweep()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        handoff?.cancel()
    }

    // MARK: - Scanning

    /// Counts one frame, and hands the card on once the scanner has settled on it
    private func read(_ frame:CardlensFrame) {
        guard let card = scanner.read(frame) else {
            showPhase(scanner.phase)
            return
        }
        tapLog("TapCard: a card was scanned")
        camera.isActive = false
        showCaptured(card)
        haptic.notificationOccurred(.success)

        let handoff = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.delegate?.cardScanned(with: Self.tapCard(from: card), and: self)
        }
        self.handoff = handoff
        DispatchQueue.main.asyncAfter(deadline: .now() + CardScanner.capturedHold, execute: handoff)
    }

    /// The card the card form takes: the number as digits only, and the expiry split into month and year
    private static func tapCard(from card:ScannedCard) -> TapCard {
        let expiry = card.expiry?.split(separator: "/").map(String.init) ?? []
        return TapCard(tapCardNumber: card.number.filter { $0.isASCII && $0.isNumber },
                       tapCardName: card.holderName,
                       tapCardExpiryMonth: expiry.count == 2 ? expiry[0] : nil,
                       tapCardExpiryYear: expiry.count == 2 ? expiry[1] : nil)
    }

    // MARK: - Drawing

    /// The corners light up as the scanner gets further: faint while it looks, half once it sees a
    /// card, fully once it is reading a number
    private func showPhase(_ phase:CardScanner.Phase) {
        let color:UIColor
        switch phase {
        case .searching: color = UIColor.white.withAlphaComponent(0.6)
        case .analysing: color = UIColor.systemGreen.withAlphaComponent(0.6)
        case .reading: color = .systemGreen
        }
        brackets.strokeColor = color.cgColor
    }

    /// Four corner brackets, one in each corner of the rect
    private func bracketsPath(in rect:CGRect) -> CGPath {
        let arm = Self.bracketArm
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return path.cgPath
    }

    /// The line sweeping the frame, so the camera reads as scanning, not as a still picture. None
    /// under Reduce Motion.
    private func startSweep() {
        guard !UIAccessibility.isReduceMotionEnabled, sweepLine.layer.animation(forKey: "sweep") == nil else {
            sweepLine.isHidden = UIAccessibility.isReduceMotionEnabled
            return
        }
        let sweep = CABasicAnimation(keyPath: "position.y")
        sweep.fromValue = Self.bracketInset
        sweep.toValue = camera.bounds.height - Self.bracketInset
        sweep.duration = Self.sweepDuration
        sweep.autoreverses = true
        sweep.repeatCount = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sweepLine.layer.add(sweep, forKey: "sweep")
    }

    /// What was read, over the camera: the number across the middle, the name and the expiry
    /// along the bottom, where they sit on the card itself, on a scrim so the white text reads
    private func showCaptured(_ card:ScannedCard) {
        brackets.strokeColor = UIColor.systemGreen.cgColor
        sweepLine.layer.removeAllAnimations()
        sweepLine.isHidden = true

        capturedView.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        let number = Self.cardLabel(card.number, size: 22, weight: .semibold)
        number.adjustsFontSizeToFitWidth = true
        number.minimumScaleFactor = 0.6
        let name = Self.cardLabel(card.holderName ?? "", size: 15, weight: .medium)
        name.lineBreakMode = .byTruncatingTail
        let expiry = Self.cardLabel(card.expiry ?? "", size: 15, weight: .medium)
        expiry.setContentCompressionResistancePriority(.required, for: .horizontal)

        // Card numbers, names and expiries read left to right in every language
        let bottomRow = UIStackView(arrangedSubviews: [name, expiry])
        bottomRow.spacing = 12
        bottomRow.semanticContentAttribute = .forceLeftToRight
        for subview in [number, bottomRow] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            capturedView.addSubview(subview)
        }
        let inset:CGFloat = 20
        NSLayoutConstraint.activate([
            number.centerYAnchor.constraint(equalTo: capturedView.centerYAnchor),
            number.leadingAnchor.constraint(equalTo: capturedView.leadingAnchor, constant: inset),
            number.trailingAnchor.constraint(equalTo: capturedView.trailingAnchor, constant: -inset),
            bottomRow.leadingAnchor.constraint(equalTo: capturedView.leadingAnchor, constant: inset),
            bottomRow.trailingAnchor.constraint(equalTo: capturedView.trailingAnchor, constant: -inset),
            bottomRow.bottomAnchor.constraint(equalTo: capturedView.bottomAnchor, constant: -inset),
        ])

        capturedView.alpha = 0
        capturedView.isHidden = false
        UIView.animate(withDuration: Self.capturedFadeDuration) { self.capturedView.alpha = 1 }
        UIAccessibility.post(notification: .announcement, argument: [card.number, card.holderName, card.expiry]
            .compactMap { $0 }.joined(separator: ", "))
    }

    /// Set in a monospaced face, like the card's own embossing
    private static func cardLabel(_ text:String, size:CGFloat, weight:UIFont.Weight) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = .white
        label.font = .monospacedSystemFont(ofSize: size, weight: weight)
        label.textAlignment = .left
        label.semanticContentAttribute = .forceLeftToRight
        return label
    }

    // MARK: - Buttons

    @objc private func closeTapped() {
        tapLog("TapCard: the payer closed the scanner")
        dismiss(animated: true)
    }

    @objc private func torchTapped() {
        camera.isTorchOn.toggle()
        updateTorchButton()
    }

    private func updateTorchButton() {
        let on = camera.isTorchOn
        let symbol = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        torchButton.setImage(UIImage(systemName: on ? "flashlight.on.fill" : "flashlight.off.fill",
                                     withConfiguration: symbol), for: .normal)
        torchButton.tintColor = on ? .systemYellow : .white
        torchButton.accessibilityTraits = on ? [.button, .selected] : .button
    }
}

/// Hears the payer swiping the scanner away
extension TapScannerViewController: UIAdaptivePresentationControllerDelegate {
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        tapLog("TapCard: the payer closed the scanner")
    }
}
