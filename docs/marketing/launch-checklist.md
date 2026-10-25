# Forma launch checklist

Last updated: 2026-10-24. Scope: work that lives outside this repository. Each row is either **Ready** in the repo or **Blocked on owner**.

## Store products

| Item | Status | What remains | Where |
|---|---|---|---|
| App Store Connect subscription group | Blocked on owner | Create one auto-renewable subscription group with `forma_pro_monthly` at $4.99/month and `forma_pro_yearly` at $29.99/year. Attach a 7-day free trial to both. | Pricing copy: `site/index.html#pricing`. Paywall UI: `lib/ui/views/paywall_sheet.dart`. |
| Play Console subscriptions | Blocked on owner | Create `forma_pro_monthly` and `forma_pro_yearly` with matching base plans and a 7-day free trial. Use the same product IDs as iOS. | Android package: `com.shir0o.forma` in `android/app/build.gradle.kts` and `fastlane/Fastfile`. |
| Turn on Pro in the app | Blocked on owner | The paid surfaces default to hidden. `kBusinessFeatures` reads the `BUSINESS_FEATURES` compile-time flag, which defaults to `false`. Build with `--dart-define=BUSINESS_FEATURES=true`, then test the purchase, restore, trial, and cancel paths. | `lib/config/feature_flags.dart`, `lib/config/pricing.dart`, `lib/ui/views/paywall_sheet.dart`. |
| Worker deployment and app URL | Blocked on owner | Provision Cloudflare, apply the D1 migrations, deploy the Worker, and set the `API_BASE_URL` repository variable. Without it, Connect AI shows "Server not configured". | `README.md`, `backend/wrangler.jsonc`, `backend/d1/migrations/`. |
| Product ID parity check | Ready | The site copy and `lib/config/pricing.dart` agree on $4.99/$29.99/7 days, and the two product IDs are fixed in `lib/config/pricing.dart`. Recheck after the store products exist. | `lib/config/pricing.dart`, `site/index.html#pricing`, this file. |
| Free tier AI scope | Blocked on owner | Confirm whether Free includes read-only AI access. The Connect AI screen currently says it does, while the brief and the site say MCP is Pro. Align the app, site, and store copy before release. | `lib/ui/views/connect_ai_view.dart`, `site/index.html#compare`, `fastlane/metadata/android/en-US/full_description.txt`. |

## Store listing assets

| Item | Status | What remains | Where |
|---|---|---|---|
| iOS screenshots | Blocked on owner | Capture from the real build. 6.9-inch portrait: 1320 x 2868. 6.5-inch: 1284 x 2778 or 1242 x 2688. iPad 13-inch: 2064 x 2752 if the iPad target stays enabled. | iPad support is currently on: `TARGETED_DEVICE_FAMILY = "1,2"` in `ios/Runner.xcodeproj/project.pbxproj`. |
| Android screenshots | Blocked on owner | 2 to 8 phone screenshots, 16:9 or 9:16, 1080 x 1920 or 1440 x 2560 recommended. Capture the logger, an AI change card with Undo, and the free versus Pro comparison. | Text listing is ready in `fastlane/metadata/android/en-US/`. |
| Android feature graphic and icon | Blocked on owner | Feature graphic 1024 x 500. App icon 512 x 512, 32-bit PNG. | `fastlane/metadata/android/en-US/` currently holds text only. |
| Android listing copy | Ready | Title, short description, and full description are written and within the Play limits: 30, 80, and 4000 characters. | `fastlane/metadata/android/en-US/title.txt`, `short_description.txt`, `full_description.txt`. |

## Legal and support

| Item | Status | What remains | Where |
|---|---|---|---|
| Privacy policy URL | Blocked on owner | Host `site/privacy.html` on a public HTTPS URL and enter it in App Store Connect and Play Console. | `site/privacy.html`. The canonical URL still contains `YOUR_DOMAIN`. |
| Terms of use URL | Blocked on owner | Host `site/terms.html` on a public HTTPS URL and enter it in both stores. | `site/terms.html`. The canonical URL still contains `YOUR_DOMAIN`. |
| Support URL and email | Blocked on owner | Publish a support page or use a monitored mailbox. Replace `support@YOUR_DOMAIN` in all three site pages. | `site/index.html`, `site/privacy.html`, `site/terms.html`, `site/README.md`. |
| Data controller and governing law | Blocked on owner | Replace `[LEGAL ENTITY NAME]`, `[REGISTERED ADDRESS]`, and `[GOVERNING LAW]`. Have the privacy policy and terms reviewed for your jurisdiction. | `site/privacy.html`, `site/terms.html`. |
| App privacy and data safety forms | Blocked on owner | Answer the store questionnaires using the current build: local-first storage, optional anonymous account, Worker copy for MCP, no third-party analytics. If analytics are added, update the policy first. | `site/privacy.html` section 05. `pubspec.yaml` has no analytics dependency. |

## Review and identity

| Item | Status | What remains | Where |
|---|---|---|---|
| Demo account for review | Blocked on owner | No sign-in is required, so App Review can use the free tier without credentials. For Pro and MCP, provide sandbox purchase steps and review notes. Do not put a live AI token in the notes. | `lib/ui/views/connect_ai_view.dart` says no email or sign-in is needed. |
| iOS bundle identifier | Blocked on owner | The iOS target still uses `com.workoutplanner.workoutPlanner`, while Android uses `com.shir0o.forma`. Decide the final identifier before creating the App Store Connect app. Changing it later splits the app identity. | `ios/Runner.xcodeproj/project.pbxproj`, `android/app/build.gradle.kts`, `fastlane/Fastfile`. |
| Analytics choice | Blocked on owner | The current build has none. Choose either to ship with none, which matches the privacy policy, or to add a tool and update the policy, the Free card copy in `site/index.html`, App Privacy answers, and the Play data safety form before release. | `pubspec.yaml`, `site/index.html`, `site/privacy.html`. |
| Domain and site placeholders | Blocked on owner | Replace every `YOUR_DOMAIN`, legal placeholder, and store-link slot. Publish the site. | Checklist: `site/README.md`. |

## Ready now

| Item | Status | Notes |
|---|---|---|
| Landing page copy and layout | Ready | `site/index.html` is static, responsive, and has no JavaScript or external libraries. |
| Privacy and terms drafts | Ready | Both pages match the current storage, token, revocation, and deletion behavior. Pending owner placeholders and legal review. |
| Android listing text | Ready | `fastlane/metadata/android/en-US/` is complete. |
| No-analytics baseline | Ready | No analytics, crash reporting, or advertising SDKs are present in the current dependency list. |
