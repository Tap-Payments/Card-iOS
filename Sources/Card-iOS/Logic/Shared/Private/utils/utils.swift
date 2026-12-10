//
//  utils.swift
//  Card-iOS
//
//  Created by Osama Rabie on 08/09/2023.
//

import Foundation
import UIKit
import CoreTelephony
import SharedDataModels_iOS

/// Everything the card sdk needs from the network: where the servers are, the encryption keys the
/// headers are signed with, the cdn file that can override them, and the call that gets the card form
internal class UrlBasedUtils {
    //MARK: - Base urls & keys

    /// The base url of the checkout mw, the config api lives under it
    internal static var checkoutMWBaseURL:String = "https://mw-sdk.dev.tap.company/v2/"
    /// The config api. Takes the card configuration and answers with the url of the card form to load
    internal static var cardConfigApiUrl:String {
        return "\(checkoutMWBaseURL)button/config"
    }
    /// The public key to use in case of sandbox transaction
    internal static var sandboxEncryptionKey:String = """
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC8AX++RtxPZFtns4XzXFlDIxPB
h0umN4qRXZaKDIlb6a3MknaB7psJWmf2l+e4Cfh9b5tey/+rZqpQ065eXTZfGCAu
BLt+fYLQBhLfjRpk8S6hlIzc1Kdjg65uqzMwcTd0p7I4KLwHk1I0oXzuEu53fU1L
SZhWp4Mnd6wjVgXAsQIDAQAB
-----END PUBLIC KEY-----
"""
    /// The public key to use in case of production transaction
    internal static var productionEncryptionKey:String = """
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC8AX++RtxPZFtns4XzXFlDIxPB
h0umN4qRXZaKDIlb6a3MknaB7psJWmf2l+e4Cfh9b5tey/+rZqpQ065eXTZfGCAu
BLt+fYLQBhLfjRpk8S6hlIzc1Kdjg65uqzMwcTd0p7I4KLwHk1I0oXzuEu53fU1L
SZhWp4Mnd6wjVgXAsQIDAQAB
-----END PUBLIC KEY-----
"""
    /// The encryption key the headers are signed with, picked by the merchant's public key
    /// - Parameter publicKey: The merchant's public key pk_.....
    internal static func publicEncryptionKey(for publicKey:String) -> String {
        if publicKey.contains("test") {
            return sandboxEncryptionKey
        }else{
            return productionEncryptionKey
        }
    }

    //MARK: - CDN

    /// The CDN file holding the encryption keys our backend wants us to use
    internal static let cdnConfigurationURL:String = "https://tap-sdks.b-cdn.net/mobile/card/1.0.3/base_url.json"

    /// Loads the encryption keys from the CDN, then calls back regardless of the result
    /// as the embedded defaults are used as a fallback
    /// - Parameter completion: Called once the CDN data has been loaded and applied. Not on the main thread
    static func loadCDNConfiguration(completion: @escaping () -> Void = {}) {
        guard let url:URL = URL(string: cdnConfigurationURL) else {
            // Use the default embedded values as a fallback
            completion()
            return
        }
        var cdnRequest = URLRequest(url: url)
        cdnRequest.timeoutInterval = 2
        cdnRequest.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        URLSession.shared.dataTask(with: cdnRequest) { data, response, error in
            if data == nil {
                NSLog("TapCard: the cdn configuration did not load, using the embedded keys. \(error?.localizedDescription ?? "")")
            }
            applyCDNConfiguration(data: data)
            completion()
        }.resume()
    }

    /// Saves the data loaded from the CDN to be used afterwards
    /// - Parameter data: The data loaded from the CDN file
    static func applyCDNConfiguration(data: Data?) {
        guard let data = data else { return }
        do {
            if let cdnResponse:[String:String] = try JSONSerialization.jsonObject(with: data, options: []) as? [String: String],
               let sandboxEncryptionKey:String = cdnResponse["testEncKey"],
               let productionEncryptionKey:String = cdnResponse["prodEncKey"] {
                UrlBasedUtils.sandboxEncryptionKey = sandboxEncryptionKey
                UrlBasedUtils.productionEncryptionKey = productionEncryptionKey
                // `baseURL` in this file is the old card wrapper page, which released versions still load.
                // The config api is not that, so it is not taken from here
            }
        } catch {}
    }

    //MARK: - Card form url

    ///  Asks the config api for the card form url.
    ///
    ///  The configuration is posted as the body and the api answers with the `redirect_url` of a page
    ///  that already knows it, so the configuration never travels inside the url the web view loads.
    ///  The application & mdn headers go both in the body, where the card form reads them, and on the
    ///  request itself, the same way the pay button signs its calls to the mw.
    ///  - Parameter configuration: The card configuration, as it should reach the card form
    ///  - Parameter headers: The application & mdn headers, from `generateApplicationHeader()`
    ///  - Parameter completion: Called with the card form url, or with the error that stopped it. Not on the main thread
    static func requestCardFormUrl(with configuration: [String : Any], headers: [String:String], completion: @escaping (_ cardFormUrl:URL?, _ error:String?) -> Void) {
        guard let configApiUrl:URL = URL(string: cardConfigApiUrl) else {
            completion(nil, "invalid config api url \(cardConfigApiUrl)")
            return
        }

        var body:[String:Any] = configuration
        body["headers"] = headers

        let bodyData:Data
        do {
            bodyData = try JSONSerialization.data(withJSONObject: body, options: [])
        } catch {
            completion(nil, "request error \(error.localizedDescription)")
            return
        }

        var request = URLRequest(url: configApiUrl)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.timeoutInterval = Constants.timeoutInterval
        request.cachePolicy = Constants.cachePolicy
        request.setValue(Constants.HTTPHeaderValueKey.jsonContentTypeHeaderValue, forHTTPHeaderField: Constants.HTTPHeaderKey.contentTypeHeaderName)
        request.setValue(Constants.HTTPHeaderValueKey.jsonContentTypeHeaderValue, forHTTPHeaderField: Constants.HTTPHeaderKey.accept)
        request.setValue(headers[Constants.HTTPHeaderKey.application] ?? "", forHTTPHeaderField: Constants.HTTPHeaderKey.application)
        request.setValue(headers[Constants.HTTPHeaderKey.mdn] ?? "", forHTTPHeaderField: Constants.HTTPHeaderKey.mdn)

        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data = data,
                  let response = response as? HTTPURLResponse,
                  error == nil else {
                completion(nil, "network error \(error?.localizedDescription ?? URLError(.badServerResponse).localizedDescription)")
                return
            }

            let responseString:String = String(data: data, encoding: .utf8) ?? ""

            guard Constants.successStatusCodes ~= response.statusCode else {
                completion(nil, "api error \(responseString.isEmpty ? "status code \(response.statusCode)" : responseString)")
                return
            }

            guard let jsonObject = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                  let redirectUrlString:String = jsonObject["redirect_url"] as? String,
                  let cardFormUrl:URL = URL(string: redirectUrlString) else {
                completion(nil, "response error \(responseString)")
                return
            }

            completion(cardFormUrl, nil)
        }.resume()
    }

    //MARK: - Network's headers
    
    /// Generates the mdn & the application required headers
    /// - Parameter headersEncryptionPublicKey: The encryption key to be used
    static func generateApplicationHeader(headersEncryptionPublicKey:String) -> [String:String] {
        return [
            Constants.HTTPHeaderKey.application: applicationHeaderValue(headersEncryptionPublicKey: headersEncryptionPublicKey),
            Constants.HTTPHeaderKey.mdn: Crypter.encrypt(TapApplicationPlistInfo.shared.bundleIdentifier ?? "", using: headersEncryptionPublicKey) ?? ""
        ]
    }
    
    
    
    /// HTTP headers that contains the device and app info
    /// - Parameter headersEncryptionPublicKey: The encryption key to be used
    static private func applicationHeaderValue(headersEncryptionPublicKey:String) -> String {
        
        var applicationDetails = applicationStaticDetails(headersEncryptionPublicKey: headersEncryptionPublicKey)
        
        let localeIdentifier = "en"
        
        applicationDetails[Constants.HTTPHeaderValueKey.appLocale] = localeIdentifier
        
        
        let result = (applicationDetails.map { "\($0.key)=\($0.value)" }).joined(separator: "|")
        
        return result
    }
    
    /// Generates at access time the required static headers by the server.
    /// - Parameter headersEncryptionPublicKey: The encryption key to be used
    static func applicationStaticDetails(headersEncryptionPublicKey:String) -> [String: String] {
        
        /*guard let bundleID = TapApplicationPlistInfo.shared.bundleIdentifier, !bundleID.isEmpty else {
         
         fatalError("Application must have bundle identifier in order to use goSellSDK.")
         }*/
        
        let bundleID = TapApplicationPlistInfo.shared.bundleIdentifier ?? ""
        
        // Not read from Bundle(for: TapCardView.self): with Swift Package Manager or a static
        // CocoaPods build, that bundle is the app's, so its version would be sent instead.
        let requirerVersion = tapCardSDKVersion
        let networkInfo = CTTelephonyNetworkInfo()
        let providers = networkInfo.serviceSubscriberCellularProviders
        
        let osName = UIDevice.current.systemName
        let osVersion = UIDevice.current.systemVersion
        let deviceName = UIDevice.current.name
        let deviceNameFiltered =  deviceName.tap_byRemovingAllCharactersExcept("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ123456789 ()")
        let deviceType = UIDevice.current.model
        let deviceModel = getDeviceCode() ?? ""
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? ""
        var simNetWorkName:String? = ""
        var simCountryISO:String? = ""
        
        if providers?.values.count ?? 0 > 0, let carrier:CTCarrier = providers?.values.first {
            simNetWorkName = carrier.carrierName
            simCountryISO = carrier.isoCountryCode
        }
        
        
        let result: [String: String] = [
            Constants.HTTPHeaderValueKey.appID: Crypter.encrypt(bundleID, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirer: Crypter.encrypt(Constants.HTTPHeaderValueKey.requirerValue, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerVersion: Crypter.encrypt(requirerVersion, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerOS: Crypter.encrypt(osName, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerOSVersion: Crypter.encrypt(osVersion, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerDeviceName: Crypter.encrypt(deviceNameFiltered, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerDeviceType: Crypter.encrypt(deviceType, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerDeviceModel: Crypter.encrypt(deviceModel, using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerSimNetworkName: Crypter.encrypt(simNetWorkName ?? "", using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.requirerSimCountryIso: Crypter.encrypt(simCountryISO ?? "", using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.deviceID: Crypter.encrypt(deviceID , using: headersEncryptionPublicKey) ?? "",
            Constants.HTTPHeaderValueKey.appType: Crypter.encrypt("app" , using: headersEncryptionPublicKey) ?? ""
        ]
        
        return result
    }
    
    
    /// A constants for the network logs
    struct Constants {
        
        internal static let authenticateParameter = "authenticate"
        
        fileprivate static let timeoutInterval: TimeInterval            = 60.0
        fileprivate static let cachePolicy:     URLRequest.CachePolicy  = .reloadIgnoringCacheData
        
        fileprivate static let successStatusCodes = 200...299
        
        fileprivate struct HTTPHeaderKey {
            
            fileprivate static let authorization            = "Authorization"
            fileprivate static let application              = "application"
            fileprivate static let sessionToken             = "session_token"
            fileprivate static let contentTypeHeaderName    = "Content-Type"
            fileprivate static let accept                   = "Accept"
            fileprivate static let token                    = "session"
            fileprivate static let mdn                      = "mdn"
            
            //@available(*, unavailable) private init() { }
        }
        
        fileprivate struct HTTPHeaderValueKey {
            
            fileprivate static let appID                    = "cu"
            fileprivate static let appLocale                = "al"
            fileprivate static let appType                  = "at"
            fileprivate static let deviceID                 = "di"
            fileprivate static let requirer                 = "aid"
            fileprivate static let requirerOS               = "ro"
            fileprivate static let requirerOSVersion        = "rov"
            fileprivate static let requirerValue            = "card-ios"
            fileprivate static let requirerVersion          = "av"
            fileprivate static let requirerDeviceName       = "rn"
            fileprivate static let requirerDeviceType       = "rt"
            fileprivate static let requirerDeviceModel      = "rm"
            fileprivate static let requirerSimNetworkName   = "rsn"
            fileprivate static let requirerSimCountryIso    = "rsc"
            
            fileprivate static let jsonContentTypeHeaderValue   = "application/json"
            
            //@available(*, unavailable) private init() { }
        }
    }
    
    
    static func getDeviceCode() -> String? {
        var systemInfo = utsname()
        uname(&systemInfo)
        let modelCode = withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                ptr in String.init(validatingUTF8: ptr)
            }
        }
        return modelCode
    }
}

internal extension Encodable {
    var dictionary: [String: Any]? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data, options: .allowFragments)).flatMap { $0 as? [String: Any] }
    }
}




internal extension NSObject {
    var requestedValues: [String: Any]? {
        get { return value(forKeyPath: "requestedValues") as? [String: Any] }
        set { setValue(newValue, forKeyPath: "requestedValues") }
    }
    func value(forKey key: String, withFilterType filterType: String) -> NSObject? {
        return (value(forKeyPath: key) as? [NSObject])?.first { $0.value(forKeyPath: "filterType") as? String == filterType }
    }
}

internal extension UIView {
    func subview(of classType: AnyClass?) -> UIView? {
        return subviews.first { type(of: $0) == classType }
    }
}
