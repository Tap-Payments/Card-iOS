# Review: `feat/card-config-api` vs `main`

Date: 14 Dec 2026. Reviewed at `aecf356`, rebased on `main` at `509a979` (PR #19).
Build and unit tests: **pass** on the iPhone 16 simulator (7 of 7, including main's
copy-guard and script-injection tests).

> **Update, after the fixes:** 3.1, 3.2 and the small things are fixed on this branch, one
> commit each (see the table below). 14 of 14 tests pass. Still open: 3.3 (dev URLs, before
> release) and 3.4.
>
> | Issue                          | Fixed in  |
> | ------------------------------ | --------- |
> | 3.1 CDN can replace the keys   | `ec9002f` |
> | 3.2 Release builds log 3DS data | `ce038d1` |
> | Scanner never recorded         | `e52f194` |
> | Old folder, unused leftovers   | `46210f5` |

---

## 1. Verdict in one look

| Question                                         | Answer                                    |
| ------------------------------------------------ | ----------------------------------------- |
| Is the branch on top of the latest `main`?       | Yes. Nothing on `main` is missing.        |
| Does it break the public API for merchants?      | No. Only new, optional callbacks.         |
| Did main's fixes (PR #12 → #19) survive?         | All but one (3.1), now fixed.             |
| New security risks?                              | High and medium fixed; 2 low left.        |
| Release blockers?                                | The dev URLs (3.3).                       |

---

## 2. Did main's latest changes survive?

What each `main` PR did, and whether the branch still has it.

| `main` PR | What it did (in plain words)                                                                 | On the branch?                                                                        |
| --------- | -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| #12       | Scanner pinned to `0.0.11`, so SPM apps on iOS 15 build                                      | ✅ `Package.swift` unchanged                                                           |
| #13       | CocoaPods publish runs by hand only                                                          | ✅ Workflow kept, with the `SDKVersion.swift` path updated to the new folder           |
| #14       | Switch to Tap's fork of SwiftEntryKit (so Card + Checkout can be added together)             | ✅ `Package.swift` and podspec unchanged                                               |
| #15, #19  | README / `MULTIPLE_TAP_SDKS.md`: install from Tap's spec repo                                | ✅ Not touched                                                                         |
| #17       | Blur bar uses only public Apple APIs (no private classes)                                    | ✅ File moved, content identical                                                       |
| #17       | Card web view only loads Tap pages (`*.tap.company`, https)                                  | ✅ Kept in `TapCardView+WebDelegate.swift`                                             |
| #17       | Values sent into the web page are JSON-escaped (no script injection)                         | ✅ Kept: `callWebSDK` / `jsLiteral`. New passkey code also uses it                     |
| #17       | 3DS page must be `https`                                                                     | ✅ Kept, and checked **before** the new passkey path too                               |
| #17       | Encryption loop is bounded (can't hang)                                                      | ✅ `Crypter.swift` moved, identical                                                    |
| #17       | Missing card URL → `onError` instead of a crash                                              | ✅ Kept                                                                                |
| #17       | **Encryption keys are constants: never taken from the CDN file (it isn't signed)**           | ✅ Undone, then fixed in `ec9002f` (3.1)                                                                 |
| #17       | No `print` of event URLs (they carry card/token data)                                        | ✅ New logs are debug builds only since `ce038d1` (3.2)                            |
| #18       | Block copy / cut in the card fields (`disableCopyAndCut`, on by default)                     | ✅ Kept. The branch dropped its own zoom-lock script on the card view, because main's guard wipes all scripts. Right call |

---

## 3. Issues found

### 3.1 HIGH: the CDN file can replace the encryption keys again (✅ fixed in `ec9002f`)

- **Main (#17)** decided: the CDN file `base_url.json` is not signed, so its keys are ignored. The keys
  became `let` constants in `TapCardView`.
- **The branch** copied Pay-Button's `UrlBasedUtils` (`Shared/Private/utils/utils.swift`). There the
  keys are `static var`, and `applyCDNConfiguration` **overwrites them** with `testEncKey` /
  `prodEncKey` from the CDN.
- The headers are now encrypted with `UrlBasedUtils`'s keys. `TapCardView.sandboxKey` /
  `productionKey` (main's constants) are still declared but **nothing reads them**.
- **Risk:** anyone who can change that CDN file (or the network on the way) can choose the key, and
  read the device and app details the headers carry.
- **Why the tests don't catch it:** they test the old `setLoadedDataFromCDN`, which is now dead code.
- **Fix:** make the two keys in `UrlBasedUtils` `let`, delete `applyCDNConfiguration`'s key part (or
  the whole CDN call, since the base URL isn't read from it either), and delete the dead
  `TapCardView.sandboxKey`, `productionKey`, `tapCardBaseUrl` and `setLoadedDataFromCDN`.
  Pay-Button-iOS has the same pattern: worth fixing there too.

### 3.2 MEDIUM: release builds log 3DS URLs and callback data (✅ fixed in `ce038d1`)

- `main` has **zero** log lines. The branch adds ~40 `NSLog` calls, and they are on in release builds.
- Most just say what is happening (fine). But some print **3DS URLs, the passkey callback URL and
  every query value in it** (`ThreeDSPasskeySession.printCallback`, `"handing the card form …"`,
  `"the passkey came back on …"`, the config-api error body).
- Those end up in the device's system log, which other tools can read.
- **Fix:** wrap the logs in `#if DEBUG`, or drop the URLs and values from the messages.

### 3.3 LOW / release blocker: development URLs

Known and intentional until the API is deployed, but must change before release:

- Config API: `https://mw-sdk.dev.tap.company/v2/button/config` (`utils.swift`)
- Passkey fallback return URL: `sdk.dev.tap.company` (`TapCardView.threeDSCallback`)

### 3.4 LOW: the card-form URL from the config API is not checked

- `requestCardFormUrl` loads whatever `redirect_url` the API returns.
- It is still safe, because main's web view guard blocks non-Tap pages. But if the API ever returns a
  non-Tap URL, the form just stays blank: no `onError`.
- **Fix:** check `TapCardView.isTapURL(cardFormUrl)` and call `onError` when it fails.

### Small things (not security) (✅ fixed in `e52f194` and `46210f5`)

- `TapCardView.cardScanner` is never set in `scanCard()`, so `teardown()` can't close an open scanner.
- `TapCardView+WebDelegate.swift` is still in the old `Logic/Private/extensions/` folder; everything
  else moved to `Shared/` or `TapCardSdk/`.
- Unused private-API helpers (`requestedValues`, `value(forKey:withFilterType:)`, `subview(of:)`)
  are still at the bottom of `utils.swift`. Main kept them too, but nothing calls them now. Delete
  them to keep App Store review clean.
- An empty `extension TapCardView { }` in `TapCardView+Scanner.swift`.

---

## 4. What the branch changes vs `main` (short)

**How the card loads**
- **Before:** the whole config was put into the URL (`…/card/wrapper?configurations=…`).
- **Now:** the config is **POSTed** to the config API, which answers with a `redirect_url` to load.
  The config no longer travels inside a URL. Same as Pay-Button.
- Locale / theme / edges / public key are now read from the config that was sent (the URL no longer
  has them).
- The request adds `paymentMethod: "card"` and `platform: "mobile"`.

**Folder layout (same as Pay-Button)**
- `Logic/Shared/Public`: `TapCardView`, delegate, config
- `Logic/Shared/Private/{utils,views,extensions,Models,enums}`: shared helpers
- `Logic/TapCardSdk/private/extensions`: card-only (scanner, 3DS)

**New, optional delegate callbacks (not breaking)**
- `onCanceled()`: payer backed out of 3DS or closed the passkey browser
- `onScannerClick()`: payer tapped "scan card"
- `onThreeDSRedirect(data:)`: a 3DS page is about to show

The old `onError("Payer canceled three ds process")` still fires after `onCanceled`, so existing
merchants see no change.

**3DS**
- Same look as Pay-Button (`TapBrowserChrome`): powered-by bar, no zoom.
- Shows after 1s of idle instead of 3s.
- **Passkey 3DS** (URL contains `passkey`, keyword `auth_payer`) opens in Safari
  (`ASWebAuthenticationSession`), because the in-app web view can't use passkeys.
- `teardown()` clears any old 3DS / scanner / passkey when the card is set up again.

**Other**
- Debug builds only: Safari Web Inspector can attach to the 3DS page.
- Example app updated for the new callbacks.

---

## 5. What is left before merging

1. ~~Fix 3.1 (keys), with a test~~: done, `ec9002f`.
2. ~~Fix 3.2 (logs behind `#if DEBUG`)~~: done, `ce038d1`.
3. ~~The small things~~: done, `e52f194` and `46210f5`. 3.4 is still open.
4. Before release: switch the dev URLs in 3.3.
5. Pay-Button-iOS still takes its keys from the CDN the same way (3.1): fix it there too.
