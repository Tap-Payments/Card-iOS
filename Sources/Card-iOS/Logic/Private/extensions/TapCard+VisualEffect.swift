//
//  TapCard+VisualEffect.swift
//  TapCardCheckOutKit
//
//  Created by Osama Rabie on 13/09/2023.
//

import Foundation
import UIKit

/// The blurred, tinted background of the "Powered by Tap" bar.
///
/// Uses public UIKit API only: a system material blur with a tint layer on top. Earlier versions
/// reached into private UIKit classes (`_UICustomBlurEffect`, `_UIVisualEffectBackdropView`) to set
/// a custom blur radius, which breaks across iOS versions and risks App Store rejection.
internal class CardVisualEffectView: UIVisualEffectView {

    /// Draws the tint above the blur.
    private let tintView = UIView()

    /// Tint color. The default value is nil.
    var colorTint: UIColor? {
        didSet { applyTint() }
    }

    /// Tint color alpha, used when `colorTint` is set. The default value is 0.0.
    var colorTintAlpha: CGFloat = 0 {
        didSet { applyTint() }
    }

    /// Kept so callers compile unchanged. The public API has no custom blur radius: the system
    /// material decides it.
    var blurRadius: CGFloat = 0

    /// Kept so callers compile unchanged; not used.
    var scale: CGFloat = 1

    // MARK: - Initialization

    public override init(effect: UIVisualEffect?) {
        super.init(effect: effect)
        commonInit()
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        commonInit()
    }

    private func commonInit() {
        if effect == nil {
            effect = UIBlurEffect(style: .systemUltraThinMaterial)
        }
        tintView.frame = contentView.bounds
        tintView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tintView.isUserInteractionEnabled = false
        contentView.addSubview(tintView)
    }

    private func applyTint() {
        tintView.backgroundColor = colorTint?.withAlphaComponent(colorTintAlpha)
    }
}
