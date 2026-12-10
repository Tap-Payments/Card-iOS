//
//  TapCardView.swift
//  TapCardCheckOutKit
//
//  Created by MahmoudShaabanAllam on 07/09/2023.
//

import UIKit
import WebKit
import SharedDataModels_iOS
import Foundation
import TapCardScannerWebWrapper_iOS
import AVFoundation
import SwiftEntryKit

/// The custom view that provides an interface for the Tap card sdk form
@objc public class TapCardView: UIView {
    /// The web view used to render the tap card sdk
    internal var webView: WKWebView?
    /// A protocol that allows integrators to get notified from events fired from Tap card sdk
    internal var delegate: TapCardViewDelegate?
    /// Holds a reference to the prefilling card number if  any
    internal var cardNumber:String = ""
    /// Holds a reference to the prefilling card expiry if  any
    internal var cardExpiry:String = ""
    /// Defines the scanner object to be called whenever needed
    internal var fullScanner:TapFullScreenScannerViewController?
    /// Defines the UIViewController passed from the parent app to present the scanner controller within
    internal var presentScannerIn:UIViewController? = nil
    /// keeps a hold of the loaded card form url, the one the config api answered with
    internal var currentlyLoadedCardConfigurations:URL?
    /// keeps a hold of the configurations the card form was asked for. The url no longer carries
    /// them, so the locale, theme, edges and public key are read from here
    internal var currentlyLoadedConfigDict:[String:Any]?
    /// holds the initial width
    internal var initialWidth:CGFloat = 0
    /// The card scanner currently on screen, nil when there is none
    internal weak var cardScanner:TapScannerViewController?
    /// The 3ds page currently loading or on screen, nil when there is none
    internal var threeDsView:ThreeDSView?
    /// The passkey authentication running in the system browser, nil when there is none
    internal var threeDSPasskeySession:ThreeDSPasskeySession?
    /// The last 3ds the card form asked for, so a passkey callback still knows its return url
    internal var lastCardRedirection:CardRedirection?
    /// Whether the passkey browser runs as a private session. Drops the "wants to use .. to sign in"
    /// alert at the cost of safari's shared cookies
    internal static var threeDSPrefersEphemeralSession:Bool = true
    /// The return url a passkey authentication falls back to when the card form named none
    internal static var threeDSCallback:ThreeDSCallback = .https(host: "sdk.dev.tap.company", path: "/")
    /// The headers encryption key, picked by the public key the card was configured with
    internal var headersEncryptionPublicKey:String {
        return UrlBasedUtils.publicEncryptionKey(for: getCardKey())
    }
    //MARK: - Init methods
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        commonInit()
    }
    
    //MARK: - Private methods
    /// Used as a consolidated method to do all the needed steps upon creating the view
    private func commonInit() {
        setupWebView()
        setupConstraints()
    }
    
    
    /// Used to open a url inside the Tap card web sdk.
    /// - Parameter url: The url needed to load.
    internal func openUrl(url: URL?) {
        guard let url = url else { return }
        // Store it for further usages
        currentlyLoadedCardConfigurations = url
        // instruct the web view to load the needed url
        var request = URLRequest(url: url)
        request.setValue(TapApplicationPlistInfo.shared.bundleIdentifier ?? "", forHTTPHeaderField: "referer")
        DispatchQueue.main.async {
            self.webView?.navigationDelegate = self
            self.webView?.load(request)
        }
    }
    
    /// used to setup the constraint of the Tap card sdk view
    private func setupWebView() {
        // Creates needed configuration for the web view
        let config = WKWebViewConfiguration()
        // The card form is not something to pinch out of shape or double tap into
        config.tap_disableZoom()
        webView = WKWebView(frame: .zero, configuration: config)
        // Lets safari's web inspector attach, in debug builds only
        webView?.tap_allowInspectionInDebugBuilds()
        webView?.tap_disableZoom()
        // Let us make sure it is of a clear background and opaque, not to interfer with the merchant's app background
        webView?.isOpaque = false
        webView?.backgroundColor = UIColor.clear
        webView?.scrollView.backgroundColor = UIColor.clear
        webView?.scrollView.bounces = false
        webView?.scrollView.delegate = self
        webView?.scrollView.showsVerticalScrollIndicator = false
        webView?.isHidden = false
        // Let us add it to the view
        self.backgroundColor = .clear
        self.addSubview(webView!)
    }
    
    
    /// Setup Constaraints for the sub views.
    private func setupConstraints() {
        // Defensive coding
        guard let webView = self.webView else {
            return
        }
        
        // Preprocessing needed setup
        webView.translatesAutoresizingMaskIntoConstraints = false
        
        // Define the web view constraints
        let top  = webView.topAnchor.constraint(equalTo: self.topAnchor)
        let left = webView.leftAnchor.constraint(equalTo: self.leftAnchor, constant: 4)
        let right = webView.rightAnchor.constraint(equalTo: self.rightAnchor, constant: -4)
        let bottom = webView.bottomAnchor.constraint(equalTo: self.bottomAnchor)
        let cardHeight = self.heightAnchor.constraint(equalToConstant: 95)
        let cardWidth = self.widthAnchor.constraint(equalToConstant: self.frame.width)
        
        // Activate the constraints
        constraints.first { $0.firstAnchor == heightAnchor }?.isActive = false
        constraints.first { $0.firstAnchor == widthAnchor }?.isActive = false
        
        NSLayoutConstraint.activate([left, right, top, bottom, cardHeight,cardWidth])
        DispatchQueue.main.async {
            self.layoutIfNeeded()
            self.updateConstraints()
            self.layoutSubviews()
            self.initialWidth = self.frame.width
            self.webView?.layoutIfNeeded()
        }
        
    }
    
    
    /// Auto adjusts the height of the card view
    /// - Parameter to newHeight: The new height the card view should expand/shrink to
    internal func changeHeight(to newHeight:Double?) {
        // make sure we are in the main thread
        DispatchQueue.main.async {
            // move to the new height or safely to the default height
            let currentWidth:CGFloat = self.frame.width
            
            let cardHeight = self.heightAnchor.constraint(equalToConstant: (newHeight ?? 95) + 15.0)
            let cardWidth = self.widthAnchor.constraint(equalToConstant: currentWidth)
            
            // Activate the constraints
            self.constraints.first { $0.firstAnchor == self.heightAnchor }?.isActive = false
            self.constraints.first { $0.firstAnchor == self.widthAnchor }?.isActive = false
            NSLayoutConstraint.activate([cardHeight,cardWidth])
            // Update the layout of the affected views
            self.layoutIfNeeded()
            self.updateConstraints()
            self.layoutSubviews()
            self.webView?.layoutIfNeeded()
            self.delegate?.onHeightChange?(height: newHeight ?? 95)
        }
    }
    
    
    /// Takes down everything a running payment put on screen and forgets what it left behind,
    /// without touching the card form itself .. a 3ds page, the card scanner, a passkey running in
    /// safari, and the redirection details a later challenge would read the return url out of
    internal func teardown() {
        let work:() -> Void = { [weak self] in
            guard let self = self else { return }

            if self.threeDsView != nil {
                self.threeDsView = nil
                TapBrowserChrome.dismiss(name: TapBrowserChrome.threeDSEntryName)
            }

            if let scanner:TapScannerViewController = self.cardScanner {
                self.cardScanner = nil
                scanner.presentingViewController?.dismiss(animated: false)
            }

            // Closes the browser without telling the delegate, the payment it belonged to is over
            self.threeDSPasskeySession?.cancel()
            self.threeDSPasskeySession = nil

            self.lastCardRedirection = nil
        }

        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    //MARK: - Public init methods
    /*///  configures the tap card sdk with the needed configurations for it to work
    ///  - Parameter config: The configurations model
    ///  - Parameter delegate:A protocol that allows integrators to get notified from events fired from Tap card sdk
    ///  - Parameter presentScannerIn: We will need a reference to the controller that we can present from the card scanner feature
    @objc public func initTapCardSDK(config: TapCardConfiguration, delegate: TapCardViewDelegate? = nil, presentScannerIn:UIViewController? = nil) {
        self.delegate = delegate
        config.operatorModel = .init(publicKey: config.publicKey, metadata: generateApplicationHeader())
        
        self.presentScannerIn = presentScannerIn
        do {
            try openUrl(url: URL(string: generateTapCardSdkURL(from: config)))
        }catch {
            self.delegate?.onError?(data: "{error:\(error.localizedDescription)}")
        }
    }*/
    
    ///  configures the tap card sdk with the needed configurations for it to work
    ///  - Parameter config: The configurations dctionary. Recommended, as it will make you able to customly add models without updating
    ///  - Parameter delegate:A protocol that allows integrators to get notified from events fired from Tap card sdk
    ///  - Parameter presentScannerIn: We will need a reference to the controller that we can present from the card scanner feature
    @objc public func initTapCardSDK(configDict: [String : Any], delegate: TapCardViewDelegate? = nil, presentScannerIn:UIViewController? = nil, cardNumber:String = "", cardExpiry:String = "") {
        
        // Whatever the last configuration left on screen does not belong to this one
        teardown()
        self.delegate = delegate
        self.presentScannerIn = presentScannerIn ?? self.parentViewController
        // Remove any non numerical charachters for passed card number and date
        self.cardNumber = cardNumber.tap_byRemovingAllCharactersExcept("0123456789")
        self.cardExpiry = cardExpiry.tap_byRemovingAllCharactersExcept("0123456789/")
        
        // We will have to add app related information to the request
        var updatedConfigurations:[String:Any] = configDict
        updatedConfigurations["sdkVersion"] = "1"
        // Tells the config api which form to answer with, and that it is rendered inside an app
        updatedConfigurations["paymentMethod"] = "card"
        updatedConfigurations["platform"] = "mobile"
        // We will have to force NFC to false in iOS
        self.update(dictionary: &updatedConfigurations, at: ["features","alternativeCardInputs","cardNFC"], with: false)
        // Kept before anything is generated, the headers are encrypted with a key picked by the public key in here
        currentlyLoadedConfigDict = updatedConfigurations

        // Then we need to load base url and encryption keys from cdn
        // We will first need to try to load the latest base url from the CDN to make sure our backend doesn't want us to look somewhere else
        UrlBasedUtils.loadCDNConfiguration {
            // we need to ask the config api for the card form
            self.postLoadingFromCDN(configDict: updatedConfigurations, delegate: delegate)
        }
    }


    /// Asks the config api for the card form, once the encryption keys from the cdn are in, and loads it
    /// - Parameter configDict: The card configurations, ready to be sent
    /// - Parameter delegate: The card delegate
    internal func postLoadingFromCDN(configDict: [String : Any], delegate: TapCardViewDelegate? = nil) {
        // Generated now and not earlier, so they are encrypted with the keys the cdn just gave us
        let headers:[String:String] = UrlBasedUtils.generateApplicationHeader(headersEncryptionPublicKey: headersEncryptionPublicKey)
        NSLog("TapCard: asking the config api for the card form")
        UrlBasedUtils.requestCardFormUrl(with: configDict, headers: headers) { cardFormUrl, error in
            DispatchQueue.main.async {
                guard let cardFormUrl = cardFormUrl else {
                    NSLog("TapCard: the card form did not load, \(error ?? "no reason given")")
                    // Valid json, so a merchant parsing it does not trip over it
                    let errorData:Data? = try? JSONSerialization.data(withJSONObject: ["error": error ?? "Failed to load the card form"])
                    self.delegate?.onError?(data: errorData.flatMap { String(data: $0, encoding: .utf8) } ?? "{\"error\":\"Failed to load the card form\"}")
                    return
                }
                NSLog("TapCard: loading the card form")
                self.openUrl(url: cardFormUrl)
            }
        }
    }
    
    /*///  configures the tap card sdk with the needed configurations for it to work
    ///  - Parameter config: The configurations string json format. Recommended, as it will make you able to customly add models without updating
    ///  - Parameter delegate:A protocol that allows integrators to get notified from events fired from Tap card sdk
    ///  - Parameter presentScannerIn: We will need a reference to the controller that we can present from the card scanner feature
    @objc public func initTapCardSDK(configString: String, delegate: TapCardViewDelegate? = nil, presentScannerIn:UIViewController? = nil) {
        self.delegate = delegate
        self.presentScannerIn = presentScannerIn
        openUrl(url: URL(string: generateTapCardSdkURL(from: configString))!)
    }*/
    
    
    //MARK: - Public interfaces
    
    /// Wil start the process of generating a `TapToken` with the current card data
    @objc public func generateTapToken() {
        // Let us instruct the card sdk to start the tokenizaion process
        endEditing(true)
        webView?.evaluateJavaScript("window.generateTapToken()")
    }
    
    private func update(dictionary dict: inout [String: Any], at keys: [String], with value: Any) {

        if keys.count < 2 {
            for key in keys { dict[key] = value }
            return
        }

        var levels: [[AnyHashable: Any]] = []

        for key in keys.dropLast() {
            if let lastLevel = levels.last {
                if let currentLevel = lastLevel[key] as? [AnyHashable: Any] {
                    levels.append(currentLevel)
                }
                else if lastLevel[key] != nil, levels.count + 1 != keys.count {
                    break
                } else { return }
            } else {
                if let firstLevel = dict[keys[0]] as? [AnyHashable : Any] {
                    levels.append(firstLevel )
                }
                else { return }
            }
        }

        if levels[levels.indices.last!][keys.last!] != nil {
            levels[levels.indices.last!][keys.last!] = value
        } else { return }

        for index in levels.indices.dropLast().reversed() {
            levels[index][keys[index + 1]] = levels[index + 1]
        }

        dict[keys[0]] = levels[0]
    }
}
