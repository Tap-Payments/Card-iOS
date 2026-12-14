# Review: `feat/card-config-api` vs `main`

Date: 14 Dec 2026. Branch rebased on `main` at `509a979` (PR #19).
Build and unit tests: **pass** on the iPhone 16 simulator, 14 of 14 (main's copy-guard and
script-injection tests, plus the new key and scanner tests).

---

## 1. Verdict in one look

| Question                                    | Answer                                              |
| ------------------------------------------- | --------------------------------------------------- |
| Is the branch on top of the latest `main`?  | Yes. Nothing on `main` is missing.                  |
| Does it break the public API for merchants? | No. Only new, optional callbacks.                   |
| Did main's fixes (PR #12 → #19) survive?    | Yes.                                                |
| Security risks left?                        | 1 low (3.2).                                        |
| Release blockers?                           | The dev URLs (3.1).                                 |

---

## 2. Did main's latest changes survive?

What each `main` PR did, and whether the branch still has it.

| `main` PR | What it did (in plain words)                                                     | On the branch?                                                                                                            |
| --------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| #12       | Scanner pinned to `0.0.11`, so SPM apps on iOS 15 build                          | ✅ `Package.swift` unchanged. `Package.resolved` now matches it too (`86a5ed2`)                                            |
| #13       | CocoaPods publish runs by hand only                                              | ✅ Workflow kept, with the `SDKVersion.swift` path updated to the new folder                                               |
| #14       | Switch to Tap's fork of SwiftEntryKit (so Card + Checkout can be added together) | ✅ `Package.swift` and podspec unchanged                                                                                   |
| #15, #19  | README / `MULTIPLE_TAP_SDKS.md`: install from Tap's spec repo                    | ✅ Not touched                                                                                                             |
| #17       | Blur bar uses only public Apple APIs (no private classes)                        | ✅ File moved, content identical. The unused private-API helpers are deleted too (`46210f5`)                               |
| #17       | Card web view only loads Tap pages (`*.tap.company`, https)                      | ✅ Kept in `TapCardView+WebDelegate.swift`                                                                                 |
| #17       | Values sent into the web page are JSON-escaped (no script injection)             | ✅ Kept: `callWebSDK` / `jsLiteral`. The new passkey code uses it too                                                      |
| #17       | 3DS page must be `https`                                                         | ✅ Kept, and checked **before** the new passkey path too                                                                   |
| #17       | Encryption loop is bounded (can't hang)                                          | ✅ `Crypter.swift` moved, identical                                                                                        |
| #17       | Missing card URL → `onError` instead of a crash                                  | ✅ Kept                                                                                                                    |
| #17       | Encryption keys are constants, never taken from the CDN file (it isn't signed)   | ✅ Constants in `UrlBasedUtils`; the CDN file is no longer downloaded                                                                      |
| #17       | No `print` of event URLs (they carry card/token data)                            | ✅ The new logs run in debug builds only (`tapLog`)                                                                  |
| #18       | Block copy / cut in the card fields (`disableCopyAndCut`, on by default)         | ✅ Kept. The branch dropped its own zoom-lock script on the card view, because main's guard wipes all scripts. Right call |

---

## 3. Open issues

### 3.1 LOW / release blocker: development URLs

Known and intentional until the API is deployed, but must change before release:

- Config API: `https://mw-sdk.dev.tap.company/v2/button/config` (`utils.swift`)
- Passkey fallback return URL: `sdk.dev.tap.company` (`TapCardView.threeDSCallback`)

### 3.2 LOW: the card-form URL from the config API is not checked

- `requestCardFormUrl` loads whatever `redirect_url` the API returns.
- It is still safe, because main's web view guard blocks non-Tap pages. But if the API ever returns a
  non-Tap URL, the form just stays blank: no `onError`.
- **Fix:** check `TapCardView.isTapURL(cardFormUrl)` in `loadCardForm` and call `onError` when it
  fails.

---

## 4. What the branch changes vs `main` (short)

**How the card loads**
- **Before:** the SDK downloaded a CDN file, then put the whole config into the URL
  (`…/card/wrapper?configurations=…`).
- **Now:**
  - There is no CDN download.
  - The config is **POSTed** to the config API, which answers with a `redirect_url` to load. The
    config no longer travels inside a URL. Same as Pay-Button.
  - Locale / theme / edges / public key are read from the config that was sent, because the URL no
    longer has them.
  - The request adds `paymentMethod: "card"` and `platform: "mobile"`.
  - The headers are encrypted with the keys built into the SDK.

**Folder layout (same as Pay-Button)**
- `Logic/Shared/Public`: `TapCardView`, delegate, config
- `Logic/Shared/Private/{utils,views,extensions,Models,enums}`: shared helpers
- `Logic/TapCardSdk/private/extensions`: card-only (web delegate, scanner, 3DS)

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
- `teardown()` clears any old 3DS page, scanner or passkey when the card is set up again.

**Scanner**
- One at a time; closed by `teardown()` when the card is set up again.

**Other**
- Logs of each step, in debug builds only (`tapLog`).
- Debug builds only: Safari Web Inspector can attach to the 3DS page.
- Example app updated for the new callbacks.

---

## 5. What is left

| # | What                                                            | When                         |
| - | --------------------------------------------------------------- | ---------------------------- |
| 1 | Check the card form URL from the config API (3.2)               | Before merging (small)       |
| 2 | Switch the dev URLs to production (3.1)                         | Before release               |
| 3 | Pay-Button-iOS still takes its keys from the CDN the same way   | Separate change in that repo |
| 4 | Rebase `feat/card-scanner-cardlens` onto these fixes            | Once these fixes are agreed  |
