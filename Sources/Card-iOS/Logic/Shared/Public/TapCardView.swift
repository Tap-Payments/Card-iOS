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
    /// A form loaded ahead of time with `TapCardView.preload`, shown inside this view, nil when
    /// this view loads its own
    internal var embeddedPreload:TapCardPreload?
    /// The last 3ds the card form asked for, so a passkey callback still knows its return url
    internal var lastCardRedirection:CardRedirection?
    /// Whether the passkey browser runs as a private session. Drops the "wants to use .. to sign in"
    /// alert at the cost of safari's shared cookies
    internal static var threeDSPrefersEphemeralSession:Bool = true
    /// The return url a passkey authentication falls back to when the card form named none
    internal static var threeDSCallback:ThreeDSCallback = .https(host: "sdk.dev.tap.company", path: "/")
    /// Stops the payer from copying or cutting text out of the card fields (card number, expiry,
    /// CVV, card holder name). Pasting still works. On by default.
    /// Set it before `initTapCardSDK`: it applies from the next load of the card form.
    @objc public var disableCopyAndCut:Bool = true {
        didSet { installUserScripts() }
    }
    /// The headers encryption key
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
        guard let url = url else {
            delegate?.onError?(data: "{\"error\":\"Failed to build the card url\"}")
            return
        }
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
        // Nothing the card form stores (cookies, local storage) outlives the view, and none of it is
        // shared with the merchant's own web views
        config.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: config)
        installUserScripts()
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

    /// Will handle passing the scanned data to the web based sdk
    /// - Parameter with scannedCard: The card data needed to be passed to the web card sdk
    internal func handleScanner(with scannedCard:TapCard) {
        fillCardInputs(cardNumber: scannedCard.tapCardNumber ?? "",
                       expiryDate: "\(scannedCard.tapCardExpiryMonth ?? "")/\(scannedCard.tapCardExpiryYear ?? "")",
                       cvv: scannedCard.tapCardCVV ?? "",
                       cardHolderName: scannedCard.tapCardName ?? "")
    }
    
    /// Calls a function of the card web page, passing each argument as a JSON literal, never as
    /// script source, so no value can inject code into the page that holds the card fields.
    ///
    /// It uses `evaluateJavaScript`, not `callAsyncJavaScript`: built with Xcode 27, the Swift form
    /// of `callAsyncJavaScript` links `libswiftWebKit.dylib`, which iOS 18 and older don't have,
    /// so every app would be killed at launch there.
    /// - Parameter function: The page function to call, e.g. `window.fillCardInputs`.
    /// - Parameter arguments: The values to pass: strings, numbers, booleans, arrays or dictionaries.
    internal func callWebSDK(_ function:String, _ arguments:Any...) {
        let literals = arguments.compactMap(TapCardView.jsLiteral)
        // A value that can't be encoded is dropped from the call, never pasted in as text.
        guard literals.count == arguments.count else { return }
        let script = "\(function)(\(literals.joined(separator: ",")))"
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    /// A JavaScript literal for a value. JSON is valid JavaScript, and `JSONSerialization` escapes
    /// quotes, backslashes and control characters. U+2028 and U+2029, which JSON allows in a string
    /// but older JavaScript engines treat as line breaks, are escaped as well.
    internal static func jsLiteral(_ value:Any) -> String? {
        guard JSONSerialization.isValidJSONObject([value]),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return json.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                   .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
    
    /// Asks the web sdk to fill the card fields
    internal func fillCardInputs(cardNumber:String, expiryDate:String, cvv:String, cardHolderName:String) {
        callWebSDK("window.fillCardInputs", ["cardNumber": cardNumber,
                                             "expiryDate": expiryDate,
                                             "cvv": cvv,
                                             "cardHolderName": cardHolderName])
    }
    
    /// Will do needed logic post getting a message from the web sdk that it is ready to be displayd
    internal func handleOnReady() {
        // Give a moment for the iFrame to be fully rendered
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500)) {
            self.delegate?.onReady?()
            self.prefillCardData()
        }
    }
    
    /// Will check if card number and expiry are passed by merchant, will ask the web sdk to fill them in
    internal func prefillCardData() {
        guard cardNumber.count > 6 else {
            cardNumber = ""
            cardExpiry = ""
            return
        }
        fillCardInputs(cardNumber: cardNumber, expiryDate: cardExpiry, cvv: "", cardHolderName: "")
        cardNumber = ""
        cardExpiry = ""
    }
    
    
    /// Will handle & starte the redirection process when called
    /// - Parameter data: The data string fetched from the url parameter
    internal func handleRedirection(data:String) {
        // let us make sure we have the data we need to start such a process
        guard let cardRedirection:CardRedirection = try? CardRedirection(data),
              let threeDsUrl:String = cardRedirection.threeDsUrl,
              ThreeDSView.secureURL(from: threeDsUrl) != nil,
              let _:String = cardRedirection.redirectUrl else {
            // This means, there is such an error from the integration with web sdk
            delegate?.onError?(data: "Failed to start authentication process")
            return
        }
        
        // A passkey challenge can not run inside a web view, it goes to safari instead
        lastCardRedirection = cardRedirection
        if TapCardView.requiresSystemBrowser(threeDsUrl: threeDsUrl, key: cardRedirection.keyword) {
            startFidoAuthentication(with: cardRedirection)
            return
        }

        // This means we are ok to start the authentication process
        let threeDsView:ThreeDSView = .init(frame: .zero)
        // Set to web view the needed urls
        threeDsView.cardRedirectionData = cardRedirection
        // Set the selected card locale for correct semantic rendering
        threeDsView.selectedLocale = getCardLocale()
        // Set to web view what should it when the process is canceled by the user
        threeDsView.threeDSCanceled = {
            // the card form drops the authentication it was waiting for
            self.cancelAuthenticationInWebSDK()
            // inform the merchant
            self.delegate?.onCanceled?()
            self.delegate?.onError?(data: "Payer canceled three ds process")
            // dismiss the threeds page
            SwiftEntryKit.dismiss()
        }
        // Hide or show the powered by tap based on coming parameter
        threeDsView.poweredByTapView.isHidden = !(cardRedirection.powered ?? true)
        // Set to web view what should it when the process is completed by the user
        threeDsView.redirectionReached = { redirectionUrl in
            SwiftEntryKit.dismiss {
                DispatchQueue.main.async {
                    // The issuer's page can be on any host, but where it ends up has to be a Tap
                    // page or the return host the card form announced. Nothing else is handed back
                    guard self.isAllowedAuthenticationReturn(URL(string: redirectionUrl)) else {
                        tapLog("TapCard: the 3ds ended on a url that is not an expected return page")
                        self.delegate?.onError?(data: "Failed to start authentication process")
                        return
                    }
                    self.passRedirectionDataToSDK(rediectionUrl: redirectionUrl)
                }
            }
        }
        // Set to web view what should it do when the content is loaded in the background
        threeDsView.idleForWhile = {
            DispatchQueue.main.async {
                SwiftEntryKit.display(entry: threeDsView, using: threeDsView.swiftEntryAttributes())
            }
        }
        // Tell it to start rendering 3ds content in background
        threeDsView.startLoading()
        
    }
    
    /// Tells the web sdk the process is finished with the data from backend
    /// - Parameter rediectionUrl: The url with the needed data coming from back end at the end of the currently running process
    internal func passRedirectionDataToSDK(rediectionUrl:String) {
        callWebSDK("window.loadAuthentication", rediectionUrl)
        //generateTapToken()
    }
    
    
    /// Starts the scanning process if all requirements are met
    internal func scanCard() {
        //Make sure we have something to present within
        guard let presentScannerIn = presentScannerIn else {
            let error:[String:String] = ["error":"In order to be able to use the scanner, you need to reconfigure the card and pass presentScannerIn"]
            delegate?.onError?(data: String(data: try! JSONSerialization.data(
                withJSONObject: error,
                options: []), encoding: .utf8) ?? "In order to be able to use the scanner, you need to reconfigure the card and pass presentScannerIn")
            return }
        // One scanner at a time. A second tap while one is opening or open is ignored
        guard cardScanner == nil else {
            tapLog("TapCard: a scanner is already open, ignoring this one")
            return
        }
        let scannerController:TapScannerViewController = .init()
        scannerController.delegate = self
        // Remembered so `teardown()` can close it. Weak: once the scanner is closed and released,
        // this goes back to nil on its own
        cardScanner = scannerController
        //scannerController.modalPresentationStyle = .overCurrentContext
        // Second grant the authorization to use the camera
        AVCaptureDevice.requestAccess(for: AVMediaType.video) { response in
            if response {
                //access granted
                DispatchQueue.main.async {
                    // The card was set up again while the payer answered the camera prompt,
                    // so this scanner belongs to a payment that is over
                    guard self.cardScanner === scannerController else { return }
                    presentScannerIn.present(scannerController, animated: true)
                    //SwiftEntryKit.display(entry: scannerController, using: ThreeDSView().swiftEntryAttributes())
                }
            }else {
                // No scanner will open, so a later tap can try again
                DispatchQueue.main.async {
                    if self.cardScanner === scannerController { self.cardScanner = nil }
                }
                self.delegate?.onError?(data: "{\"error\":\"The user didn't approve accessing the camera.\"}")
            }
        }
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
        releasePreloadedForm()
        self.delegate = delegate
        self.presentScannerIn = presentScannerIn ?? self.parentViewController
        // A form preloaded with these very values is shown as it is, with nothing left to load
        if showPreloadedForm(configDict: configDict, cardNumber: cardNumber, cardExpiry: cardExpiry) {
            return
        }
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

        // Then we ask the config api for the card form
        loadCardForm(configDict: updatedConfigurations)
    }
    
    /// - Returns: true for an https url whose host is tap.company or one of its subdomains.
    internal static func isTapURL(_ url:URL?) -> Bool {
        guard let url = url, url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "tap.company" || host.hasSuffix(".tap.company")
    }


    /// Asks the config api for the card form, and loads it
    /// - Parameter configDict: The card configurations, ready to be sent
    internal func loadCardForm(configDict: [String : Any]) {
        // Encrypted with the keys embedded in the sdk, never with keys taken from the network
        let headers:[String:String] = UrlBasedUtils.generateApplicationHeader(headersEncryptionPublicKey: headersEncryptionPublicKey)
        tapLog("TapCard: asking the config api for the card form")
        UrlBasedUtils.requestCardFormUrl(with: configDict, headers: headers) { cardFormUrl, error in
            DispatchQueue.main.async {
                guard let cardFormUrl = cardFormUrl else {
                    tapLog("TapCard: the card form did not load, \(error ?? "no reason given")")
                    // Valid json, so a merchant parsing it does not trip over it
                    let errorData:Data? = try? JSONSerialization.data(withJSONObject: ["error": error ?? "Failed to load the card form"])
                    self.delegate?.onError?(data: errorData.flatMap { String(data: $0, encoding: .utf8) } ?? "{\"error\":\"Failed to load the card form\"}")
                    return
                }
                // The config api names the page that will hold the card fields, so it has to be a Tap
                // page. Refusing it here tells the merchant, instead of a blank form
                guard TapCardView.isTapURL(cardFormUrl) else {
                    tapLog("TapCard: the config api named a card form that is not on Tap's domain")
                    self.delegate?.onError?(data: "{\"error\":\"Failed to load the card form\"}")
                    return
                }
                tapLog("TapCard: loading the card form")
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
        if let preload = embeddedPreload {
            preload.card.generateTapToken()
            return
        }
        callWebSDK("window.generateTapToken")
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
