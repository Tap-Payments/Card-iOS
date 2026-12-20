# Card-iOS

Tap Payments' card form for iOS apps. Drop a `TapCardView` into a screen, and your customer types a card into a form Tap hosts and checks. You get back a Tap token to charge from your server. The card number never passes through your code.

**Status:** 1.0.11 is the latest release. iOS 15.0 or later, Xcode 15 or later, Swift or Objective-C. MIT licence.

![Card-iOS demo: typing a card into the form and getting a token](https://github.com/Tap-Payments/Card-iOS/raw/main/ezgif.com-video-to-gif.gif?raw=true)

**What it does:** shows the card form (number, expiry, CVV, card holder name), detects the brand, scans a card with the camera, runs 3D Secure (including passkeys), and returns a token.

**What it does not do:** it does not charge the card. Send the token to your server and create the charge with [Tap's API](https://developers.tap.company). For a full payment page with other methods (Apple Pay, wallets, BNPL), use [Checkout-IOS](https://github.com/Tap-Payments/Checkout-IOS) instead.

## Before you start

You need:

- A Tap **public key** (`pk_test_...` for sandbox, `pk_live_...` for production). [Register with Tap](https://register.tap.company/ae/en/sell) to get one.
- Your Tap **merchant ID**, the one that belongs to that key.
- Your app's **bundle ID registered with Tap**. Tap issues the key for that bundle ID, and the SDK sends the bundle ID with every request.
- To use the card scanner, a camera usage description in your app's `Info.plist`:

  ```xml
  <key>NSCameraUsageDescription</key>
  <string>Card SDK needs it for scanner functionality</string>
  ```

## Install

> [!IMPORTANT]
> If your app also uses Checkout-IOS or TapApplePayKit-iOS, add all of Tap's SDKs the same way (all Swift Package Manager, or all CocoaPods). See [Using more than one Tap SDK](MULTIPLE_TAP_SDKS.md).

### Swift Package Manager

In Xcode, open **File > Add Package Dependencies**, paste the URL below, and add `Card-iOS` to your app target.

```
https://github.com/Tap-Payments/Card-iOS.git
```

### CocoaPods

CocoaPods trunk became read-only on 2 December 2026, so new Card-iOS versions are published to Tap's own spec repo, [Tap-Payments/PodSpecs](https://github.com/Tap-Payments/PodSpecs). List it together with trunk at the top of your Podfile: naming any source turns off the default one, and your other pods still come from trunk.

```ruby
source 'https://github.com/Tap-Payments/PodSpecs.git'
source 'https://cdn.cocoapods.org/'

platform :ios, '15.0'

target 'YourApp' do
  pod 'Card-iOS'
end
```

Then run:

```bash
pod install --repo-update
```

| Podfile sources | Card-iOS you get |
|---|---|
| Tap spec repo and trunk, as above | **1.0.11**, the latest |
| Trunk only | 1.0.10, the last version on trunk |

Staying on 1.0.10? It depends on SwiftEntryKit 2.0.0, whose pod declares iOS 9.0, and Xcode 27 builds only for iOS 15.0 and later. Add this hook to your Podfile, or the build fails with an `IPHONEOS_DEPLOYMENT_TARGET` error (put the loop inside your existing `post_install` block if you have one):

```ruby
post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
```

## Quick start

A complete screen: the card form, a Pay button that turns on once the card is valid, and the token printed when it arrives.

```swift
import UIKit
import Card_iOS

final class PaymentViewController: UIViewController {

    private let cardView = TapCardView()
    private let payButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        // 1. Lay the card view out full width. Give it no height constraint:
        //    it sizes itself to the form.
        cardView.translatesAutoresizingMaskIntoConstraints = false
        payButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cardView)
        view.addSubview(payButton)
        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            cardView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            payButton.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: 24),
            payButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        ])

        payButton.setTitle("Pay", for: .normal)
        payButton.isEnabled = false
        payButton.addTarget(self, action: #selector(pay), for: .touchUpInside)

        // 2. Configure and load the form.
        let configuration: [String: Any] = [
            "operator": ["publicKey": "pk_test_YOUR_KEY"],
            "merchant": ["id": "YOUR_MERCHANT_ID"],
            "scope": "Token",
            "purpose": "CHARGE",
            "order": ["amount": 1, "currency": "KWD"],
            "customer": [
                "name": [["lang": "en", "first": "John", "last": "Smith"]],
                "contact": ["email": "john@example.com"],
            ],
        ]
        cardView.initTapCardSDK(configDict: configuration, delegate: self, presentScannerIn: self)
    }

    // 3. Ask for a token. The result arrives in onSuccess or onError.
    @objc private func pay() {
        payButton.isEnabled = false
        cardView.generateTapToken()
    }
}

extension PaymentViewController: TapCardViewDelegate {
    func onInvalidInput(invalid: Bool) {
        payButton.isEnabled = !invalid
    }

    func onSuccess(data: String) {
        // A JSON token. Send its "id" to your server and charge it there.
        print(data)
    }

    func onError(data: String) {
        print(data)
        payButton.isEnabled = true
    }
}
```

Using a storyboard instead? Drag a `UIView` onto the screen, set its class to `TapCardView` (module `Card_iOS`), connect it to an `@IBOutlet weak var cardView: TapCardView!`, and keep step 2 onwards.

> [!TIP]
> The form takes a few seconds to load. To show it at once, [preload it](#preload-the-card-form-optional) from the screen before payment.

## Configuration

`initTapCardSDK(configDict:delegate:presentScannerIn:cardNumber:cardExpiry:)` takes the configuration as a dictionary. Build it in the app or fetch it from your server: new keys then need no app update.

`operator`, `merchant` and `order` are required. Everything else is optional and has a default.

### A full configuration

```swift
let configuration: [String: Any] = [
    "operator": ["publicKey": "pk_test_YOUR_KEY"],
    "merchant": ["id": "YOUR_MERCHANT_ID"],
    "scope": "Token",
    "purpose": "CHARGE",
    "order": [
        "amount": 1,
        "currency": "KWD",
        "id": "",
        "description": "Order description",
        "reference": "order_ref",
        "metadata": ["key": "value"],
    ],
    "invoice": ["id": ""],
    "transaction": [
        "reference": "trx_ref",
        "paymentAgreement": ["id": "", "contract": ["id": ""]],
    ],
    "customer": [
        "id": "",
        "nameOnCard": "John Smith",
        "editable": true,
        "name": [["lang": "en", "first": "John", "middle": "", "last": "Smith"]],
        "contact": [
            "email": "john@example.com",
            "phone": ["countryCode": "+965", "number": "88888888"],
        ],
    ],
    "acceptance": [
        "supportedSchemes": ["AMEX", "MADA", "MASTERCARD", "OMANNET", "VISA"],
        "supportedFundSource": ["CREDIT", "DEBIT"],
        "supportedPaymentAuthentications": ["3DS"],
    ],
    "fieldVisibility": ["card": ["cardHolder": true, "cvv": true]],
    "features": [
        "acceptanceBadge": true,
        "alternativeCardInputs": ["cardScanner": true],
        "customerCards": ["saveCard": false, "autoSaveCard": false],
    ],
    "interface": [
        "locale": "dynamic",
        "theme": "dynamic",
        "edges": "curved",
        "cardDirection": "dynamic",
        "colorStyle": "colored",
        "powered": true,
        "loader": true,
    ],
    "post": ["url": ""],
    "redirect": ["url": ""],
]
```

### Reference

#### `operator` (required)

| Key | Type | Notes |
|---|---|---|
| `publicKey` | String | Your Tap public key, `pk_test_...` or `pk_live_...`. |

#### `merchant` (required)

| Key | Type | Notes |
|---|---|---|
| `id` | String | Required. Your Tap merchant ID, one that belongs to the public key: a key can carry several merchants. Leaving it out or passing an empty string fails with "The merchant id is required". |

#### `scope` and `purpose`

| Key | Values | Notes |
|---|---|---|
| `scope` | `Token`, `AuthenticatedToken` | `Token` returns a token straight away. `AuthenticatedToken` runs 3D Secure first, then returns the token. |
| `purpose` | `CHARGE`, `AUTHORIZE`, `SAVE_TOKEN`, `SAVE_AUTHENTICATED_TOKEN` | What you will do with the token: charge it, authorize an amount to capture later, or save the card. |

#### `order` (required)

| Key | Type | Notes |
|---|---|---|
| `amount` | Number | Required. |
| `currency` | String | Required. One of `AED`, `BHD`, `EGP`, `EUR`, `GBP`, `KWD`, `OMR`, `QAR`, `SAR`, `USD`. |
| `id` | String | Your order ID. |
| `description` | String | What the customer pays for. |
| `reference` | String | Your order reference. |
| `metadata` | `[String: String]` | Your own key and value pairs. |

#### `invoice`

| Key | Type | Notes |
|---|---|---|
| `id` | String | A Tap invoice to pay with the token. |

#### `transaction`

| Key | Type | Notes |
|---|---|---|
| `id` | String | |
| `mode` | String | |
| `reference` | String | Your transaction reference. |
| `metadata` | `[String: String]` | Your own key and value pairs. |
| `cardHolderLogin` | Dictionary | `type`, `timestamp`. |
| `intent` | Dictionary | `id`. |
| `paymentAgreement` | Dictionary | `id`, and `contract` with its `id`. |

#### `customer`

| Key | Type | Notes |
|---|---|---|
| `id` | String | An existing Tap customer. |
| `nameOnCard` | String | Pre-fills the card holder name. |
| `editable` | Bool | Whether the customer can change the pre-filled card holder name. |
| `name` | Array | One entry per language: `lang` (`en`, `ar` or `dynamic`), `first`, `last`, and optional `middle`. |
| `contact` | Dictionary | `email`, and `phone` with `countryCode` and `number`. |

#### `acceptance`

| Key | Values | Notes |
|---|---|---|
| `supportedSchemes` | `AMEX`, `BENEFIT`, `MADA`, `MASTERCARD`, `MEEZA`, `OMANNET`, `VISA` | Brands the form accepts. |
| `supportedFundSource` | `CREDIT`, `DEBIT` | |
| `supportedPaymentAuthentications` | `3DS` | |
| `supportedRegions` | `LOCAL`, `REGIONAL`, `GLOBAL` | Where the card was issued. |
| `supportedCountries` | ISO country codes | Countries the card may be issued in, for example `["KW", "SA"]`. |
| `supportedPaymentTypes` | `CARD`, `DEVICE_WALLET`, `EXPRESS_CHECKOUT_WALLET`, `PASS_THRU_WALLET`, `STORED_VALUE_WALLET`, `CASH_WALLET`, `BNPL` | |

#### `fieldVisibility`

| Key | Type | Notes |
|---|---|---|
| `card.cardHolder` | Bool | Required when `card` is passed. Shows the card holder name field. |
| `card.cvv` | Bool | Shows the CVV field. |
| `card.savedCardCVV` | Bool | Asks for the CVV when a saved card is used. |

#### `features`

| Key | Default | Notes |
|---|---|---|
| `acceptanceBadge` | `true` | Shows the accepted brands under the form. |
| `alternativeCardInputs.cardScanner` | `false` | Shows the scan card button. Needs the camera usage description. |
| `alternativeCardInputs.cardNFC` | `false` | Always `false` on iOS: the SDK turns it off. |
| `customerCards.saveCard` | `true` | Shows the save card switch. |
| `customerCards.autoSaveCard` | `false` | Turns the save card switch on by default. |

#### `interface`

| Key | Values | Default |
|---|---|---|
| `locale` | `en`, `ar`, `dynamic` (the device's language) | `dynamic` |
| `theme` | `light`, `dark`, `dynamic` (the device's appearance) | `dynamic` |
| `edges` | `straight` (0 px), `curved` (8 px), `circular` (30 px) | `curved` |
| `cardDirection` | `ltr`, `rtl`, `dynamic` (follows the locale) | `dynamic` |
| `colorStyle` | `colored`, `monochrome` | `colored` |
| `powered` | Bool, shows "Powered by Tap". Hiding it needs Tap's permission, or the form returns an error. | `true` |
| `loader` | Bool, shows a loader over the form while it calls Tap. | `true` |

#### `post` and `redirect`

| Key | Type | Notes |
|---|---|---|
| `post.url` | String | Your webhook, for server-to-server updates on the result. |
| `redirect.url` | String | Where the customer is sent when the process finishes. |

## Callbacks

Every `TapCardViewDelegate` method is optional. Data arrives as a JSON string; see [callback responses](docs/CALLBACK_RESPONSES.md) for examples.

| Method | Fired when |
|---|---|
| `onReady()` | The form has loaded and can take input. |
| `onFocus()` | The customer focuses a card field. |
| `onBinIdentification(data:)` | The brand and issuer of the typed card are known. |
| `onInvalidInput(invalid:)` | The card data turns invalid (`true`) or valid (`false`). Enable your Pay button on `false`. |
| `onChangeSaveCard(enabled:)` | The customer flips the save card switch. |
| `onScannerClick()` | The customer taps scan card. The SDK opens the scanner itself. |
| `onThreeDSRedirect(data:)` | 3D Secure is about to be shown. |
| `onSuccess(data:)` | The token is ready. The form clears the card fields first. |
| `onError(data:)` | Something failed: the configuration, the network, or the card. The form clears the card fields first, so the customer types the card again. |
| `onCanceled()` | The customer backed out, for example closed the 3D Secure page. The form drops the authentication, and `onError` follows for apps that already watch it. |
| `onHeightChange(height:)` | The form changed height. Useful if you size the view yourself. |

## More options

**Pre-fill the card.** Pass `cardNumber` and `cardExpiry` (`MM/YY`) to `initTapCardSDK`. They are typed into the form once it is ready.

```swift
cardView.initTapCardSDK(configDict: configuration, delegate: self,
                        cardNumber: "4242424242424242", cardExpiry: "01/39")
```

**Card scanner.** The SDK presents the scanner from `presentScannerIn`. Leave it out and it uses the view controller that holds the card view.

**Copy and cut.** The customer can't copy or cut text out of the card fields; pasting still works. To allow it, set this before `initTapCardSDK`:

```swift
cardView.disableCopyAndCut = false
```

## Preload the card form (optional)

Loading the form takes a few seconds: the SDK asks Tap's API for it, then the page loads. Preload it from an earlier screen, and the payment screen shows it at once. In our tests on an iPhone 15 against Tap's staging servers, `onReady` came after about 4.8 s without a preload and about 30 ms with one. Your numbers depend on the network.

1. Build the configuration in one place, so the preload and the card view get the same values.
2. Call `TapCardView.preload` as early as you can.
3. On the payment screen, call `initTapCardSDK` as usual. Nothing else changes.

```swift
/// One place that builds the configuration, used by both screens
func cardConfiguration(amount: Double) -> [String: Any] {
    [
        "operator": ["publicKey": "pk_test_YOUR_KEY"],
        "merchant": ["id": "YOUR_MERCHANT_ID"],
        "scope": "Token",
        "purpose": "CHARGE",
        "order": ["amount": amount, "currency": "KWD"],
    ]
}

// The screen before payment
TapCardView.preload(configDict: cardConfiguration(amount: 10))

// The payment screen
cardView.initTapCardSDK(configDict: cardConfiguration(amount: 10), delegate: self)
```

- **Equal values only.** The preloaded form is used when the configuration, `cardNumber`, `cardExpiry` and `disableCopyAndCut` are all equal to the preload's. Anything else loads as usual and the preload is dropped. Preload again whenever a value changes, the amount included.
- **Once.** A preloaded form is used by one card view. Preload again for the next payment, for example when the payment screen closes.
- **Nothing is lost.** Callbacks the form fired while it waited, such as `onReady`, reach your delegate as soon as the card view shows it.
- **A failed preload is not used.** If the preload got `onError` before it was shown, the card view loads its own form instead.
- `TapCardView.cancelPreload()` drops a preload you no longer need.

### Preload API

```swift
TapCardView.preload(
    configDict: [String: Any],      // the same configuration you give initTapCardSDK
    cardNumber: String = "",        // the same cardNumber, if you prefill one
    cardExpiry: String = "",        // the same cardExpiry, if you prefill one
    disableCopyAndCut: Bool = true  // the same value you give initTapCardSDK
)

TapCardView.cancelPreload()
```

Both are safe to call from any thread; the work runs on the main thread. Both are `@objc`, so Objective-C apps can call them too. Calling `preload` again replaces the earlier preload. The example app shows a preloaded form under **Configure** (hold it) > **Preloaded card screen**, with the time `onReady` took.

## Troubleshooting

| You see | Likely cause |
|---|---|
| `onError` with `Invalid api Key` (code 1225) | The public key is missing or mistyped. |
| `onError` with `The merchant id is required` (code 400) | `merchant.id` is missing or empty. Pass your merchant ID. |
| `onError` with `Key Not Found` (code 1224) | The key is not known in the environment the SDK talks to, or it is not registered for your app's bundle ID. |
| `onError`: "…you need to reconfigure the card and pass presentScannerIn" | The scanner had no view controller to open from. Pass `presentScannerIn` to `initTapCardSDK`. |
| CocoaPods build fails with `IPHONEOS_DEPLOYMENT_TARGET` | You are on 1.0.10. Add the `post_install` hook from [Install](#cocoapods). |
| Duplicate symbols when using Checkout-IOS too | The Tap SDKs were added in different ways. See [Using more than one Tap SDK](MULTIPLE_TAP_SDKS.md). |

## Example app

`TapCardCheckoutExample/` shows every option on its Options screen. Options > Preloaded card screen opens a card screen with a preloaded form and shows how long it took to be ready. To try it with your own sandbox keys, copy `keys.local.example.json` to `keys.local.json` at the repository root (it is gitignored) and fill it in. Debug builds read it on the simulator and on a device; release builds never carry it.

```json
{
  "keys": [
    { "name": "My sandbox key", "publicKey": "pk_test_...", "merchantId": "" }
  ],
  "testCards": [
    { "label": "My passkey card · CVV ... · OTP ...", "number": "4...", "expiry": "12/27" }
  ]
}
```

`keys` are the sandbox keys Options > Saved key switches between. `testCards` is optional: cards that only work in your sandbox, such as passkey cards, listed before the public test cards. Keep them here, not in the code, so they stay out of the public repository. Put the CVV and OTP in the label if you need them, since only the number and expiry are pre-filled. A file that is only a list of keys still works.

The example also runs every configuration value and flow against Tap and logs a pass or fail per case. Start a debug build with the `-cardSelfTest` launch argument, for example on a simulator:

```bash
xcrun simctl launch --console booted company.tap.goSellSDKExample -cardSelfTest
```

Each result is printed as a `SELFTEST {json}` line. Use `-cardSelfTestOnly preload` instead to run only the cases whose name contains that text.

## Licence

MIT. See [LICENSE](LICENSE).
