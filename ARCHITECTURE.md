# Card SDK architecture

Card-iOS and Card-Android are built the same way and behave the same way. This file is the same in both repositories: it maps each part of the SDK to its file on each platform, and lists the rules both follow. Change both SDKs together, and keep this file in step.

The public names differ between the platforms, and stay that way so existing apps keep compiling. Everything behind them has the same parts, with the same name where the platform allows.

## Parts and where they live

iOS paths are under `Sources/Card-iOS/Logic/`. Android paths are under `tapcardformkit/src/main/java/company/tap/tapcardformkit/open/`.

| Part | Card-iOS | Card-Android |
|---|---|---|
| **Public API** | | |
| Card view | `Shared/Public/TapCardView.swift` (`TapCardView`) | `web_wrapper/TapCardKit.kt` (`TapCardKit`) |
| Load a configuration | `TapCardView.initTapCardSDK(configDict:…)` | `web_wrapper/TapCardConfiguration.kt` (`configureWithTapCardDictionaryConfiguration`) |
| Callbacks | `Shared/Public/TapCardViewDelegate.swift` | `web_wrapper/data/CardDataConfiguration.kt` (`TapCardStatusDelegate`) |
| Preload | `Shared/Public/TapCardView+Preload.swift` (`TapCardView.preload`) | `web_wrapper/TapCardPreload.kt` (`TapCardConfiguration.preload`) |
| **Loading the form** | | |
| Config API client | `Shared/Private/utils/CardConfigApi.swift` | `web_wrapper/data/network/CardConfigApi.kt` |
| Header encryption | `Shared/Private/utils/Crypter.swift` | `TapCardConfiguration.addOperatorHeaderField` (TapNetwork-Android `CryptoUtil`) |
| **Talking to the page** | | |
| Events the page sends | `Shared/Private/enums/CallBackSchemeEnum.swift` | `web_wrapper/data/CardWebEvent.kt` |
| Event routing | `TapCardSdk/private/extensions/TapCardView+WebDelegate.swift` | `web_wrapper/TapCardKit.kt` (`MyWebViewClient`) |
| Calling the page | `TapCardView.callWebSDK`, `jsLiteral` | `TapCardKit.fillCardInputs`, `loadAuthentication`, `jsLiteral` |
| Copy and cut guard | `Shared/Private/extensions/TapCardView+CopyCutGuard.swift` | `web_wrapper/CopyCutGuard.kt` |
| **Authentication** | | |
| 3D Secure page | `Shared/Private/views/ThreeDSViewController.swift`, `TapCardSdk/private/extensions/TapCardView+ThreeDS.swift` | `web_wrapper/presentation/threeDsWebView/ThreeDsWebViewActivity.kt`, `ThreeDsBottomSheetFragment.kt` |
| Where a 3D Secure may end | `TapCardView.isAllowedAuthenticationReturn` | `endsAuthentication` in `TapCardKit.kt` |
| Passkey in the browser | `Shared/Private/views/ThreeDSPasskeySession.swift`, `ThreeDSReturn.swift` | `web_wrapper/presentation/threeDsWebView/passkey/` |
| **Card input** | | |
| Card scanner | `Shared/Private/views/TapScannerViewController.swift`, `TapCardSdk/private/extensions/TapCardView+Scanner.swift` | `web_wrapper/presentation/scanner_activity/`, `web_wrapper/internal/scanner/` |
| NFC | none: iOS turns `cardNFC` off | `web_wrapper/presentation/nfc_activity/` |
| **Support** | | |
| Debug logging | `Shared/Private/utils/TapLog.swift` | `web_wrapper/internal/TapLog.kt` |
| Unit tests | `Tests/Card-iOSTests/` | `tapcardformkit/src/test/` |
| Example app | `TapCardCheckoutExample/` | `app/` |
| Example self-test | `TapCardCheckoutExample/TapCardCheckoutExample/CardFlowSelfTest.swift` | `app/src/main/java/com/example/tapcardwebsdk/selftest/CardFlowSelfTestActivity.kt` |
| Your sandbox keys | `keys.local.json` at the repository root (gitignored), read by `LocalKeys.swift` | `keys.local.json` at the repository root (gitignored), read by `local/LocalKeys.kt` |

## Rules both SDKs follow

**Loading**
- The configuration is posted to the config API (`…/v2/button/config`), which answers with the address of the card form. The configuration never travels in the address the web view loads.
- The SDK adds `sdkVersion`, `paymentMethod: card`, `platform: mobile` and the encrypted `application` and `mdn` headers.
- The card form address must be https on `tap.company`, or the merchant gets an error.
- When the config API fails, the merchant gets its status code, never the server's body.

**The page's events**
- An event is the name right after `tapCardWebSDK://`, matched whole, ignoring case. `data` is base64 JSON, except `onHeightChange`, which is a raw number.
- A missing or malformed `data` never crashes the app.
- `onValidInput` reaches the merchant as "valid" and `onInvalidInput` as "invalid". A value that can't be read counts as invalid.
- iOS only takes events from a frame on a Tap page. Android can't see the sending frame yet.

**Authentication**
- A 3D Secure ends only on a link that carries the keyword the page waits for as a query parameter, on `tap.company` or on the host of the return address the page announced.
- When the payer backs out, the SDK calls `window.cancelAuthentication()` (or `window.cancel`), then `onCanceled`, then the error merchants already watch. It never reloads the form.
- A passkey challenge runs in the system browser.

**Preload**
- Used by the next card view configured with equal values (configuration, card number, card expiry, copy and cut).
- Used once; a preload with other values is dropped.
- Callbacks fired while it waited are replayed in order.
- A preload that failed before it was shown is never used.

**Privacy and security**
- No card data, configuration or request address is logged in release builds.
- Values reach the page as JSON literals, never as script source.
- Copy and cut are blocked in the card fields by default.
- The card form keeps its own text size, whatever the system font size.
- The card row needs 348 points of width. Android shows the form scaled down in a narrower card view (`web_wrapper/NarrowFormFit.kt`); iOS doesn't yet, so keep iOS card views at least that wide.

## README layout

Both READMEs have the same sections in the same order: Before you start, Install, Quick start, Configuration (a full configuration, then one reference table per key), Callbacks, More options, Preload the card form, Troubleshooting, Example app, Licence. The configuration reference is the same on both, because the card form takes the same configuration on every platform.
