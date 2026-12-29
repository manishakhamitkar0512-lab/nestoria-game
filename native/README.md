# Nestoria · The House of Little Dreams

Open this directory as a Godot 4.8 stable project. The repository root retains the earlier browser prototype. The Godot app uses its own save format and progresses through three illustrated story scenes, five merge chains, eight restoration milestones and recurring orders.

## Automated checks

Run from this directory.

```sh
godot --headless --editor --import --quit
godot --headless --script res://tests/estate_test.gd
godot --headless --script res://tests/progression_test.gd
godot --headless --script res://tests/collection_test.gd
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script res://tests/game_test.gd
```

The last command uses an isolated save directory because it deliberately corrupts a test save to exercise recovery.

## Android

Install matching Godot export templates, a full JDK with `javac` (JDK 21 is suitable), Android SDK Platform 36 and Build Tools 36.1.0. Set the SDK paths in Godot Editor Settings. The included official Google Play Billing 3.3.0 addon is enabled for Gradle exports.

```sh
mkdir -p exports
godot --headless --install-android-build-template --export-debug Android exports/Nestoria-Android-Debug.apk
godot --headless --export-release "Android Play Bundle" exports/Nestoria.aab
```

For the release bundle, configure an upload key through Godot's release signing settings or the corresponding environment overrides. Keep signing credentials outside version control.

## iOS and purchasing

The iOS preset uses the same bundle identifier as Android, `com.nestoria.littledreams`. Export on macOS with Xcode, matching Godot templates, the Apple Developer team and a provisioning profile. The game supports the StoreKit 2 [Godot iOS plugin 0.5.0](https://github.com/hrk4649/godot_ios_plugin_iap/releases/tag/0.5.0), an MIT-licensed version documented for Godot 4.8. Install the release archive's `ios/plugins/ios-in-app-purchase` directory (including license and both XCFramework variants), enable **IOSInAppPurchase** in the iOS preset, and use iOS 15 or newer. CI verifies the release asset's published SHA-256 digest, then attempts a second unsigned export and link with this plugin. The older InAppStore adapter remains as a fallback; do not enable both plugins in the same export. StoreKit 2 responses deliver only recognized non-consumable ownership after a verified transaction, then ask the native plugin to finish the transaction. A successful complete entitlement snapshot may remove revoked products. Pending/cancelled purchases never grant ownership. Native plugin linking and store sandbox acceptance are required before release.

Configure two non-consumable store products. Use `nestoria_lantern_collection` for the island decoration and `nestoria_deluxe_pass` for the bonus rewards in the five-day merge challenge. The shop uses the localized storefront price. A successful native purchase or restore unlocks the lantern placement on the island. With no store connection, the purchase control is disabled.

Device acceptance requires testing touch and safe areas on Android and iOS, timing the board on representative hardware, checking the restoration and order curve over extended sessions, and validating purchase, cancellation, pending payment, acknowledgement, and restore with the store sandbox accounts. Physical-device and store-sandbox acceptance is still pending.

## Rewarded ads

Native builds can use the Poing Studios Godot AdMob plugin (GDScript v5). Install the addon, configure its mobile app IDs and consent flow, and set the configured ad-unit IDs through `nestoria/ads/rewarded_android` and `nestoria/ads/rewarded_ios` in Godot Project Settings. Keep these settings blank until the mobile build is ready to request ads. Verify the reward callback with test ad units before enabling production units. The game credits gems only after the SDK reports an earned reward. Browser previews show the bonus panel with the ad button disabled.


## Native challenge integration

The Main Menu now includes Special Events and Smiley Exchange. Special Events uses a separate 6×7 board and rotates across Snowberry Bakery, Starlight Workshop and Seaglass Regatta every 48 hours. Merge items on the main board or fulfill orders to earn Event Energy; event-board merges consume only Event Energy. Earn gems by discovering higher-level items, including unclaimed discoveries carried into the next rotation. Orders also grant Smileys, exchangeable for level-two items on the main board. Existing saves default to zero of both currencies. The five-day challenge now also has a dedicated 42-cell playable board; its merges advance the active daily reward goal. The original main-board progress and store-gated Deluxe rewards remain supported. Frosty Challenge is a separate 48-hour solo score challenge with milestone rewards and carryover. It is intentionally not represented as online competition.

The native project now imports 21 existing original illustrated festival props and character backgrounds from the phaser-game directory. The original 21-asset seasonal atlas adds January Kite Festival, Ganesh Celebration and Dussehra Garland Fair. Each has its own generator artwork, six distinct merge items, title and selection labels. During January, August–September and October respectively, these seasonal editions alternate with ordinary 48-hour boards. These are game season windows, not exact dates for movable religious holidays. The existing save, currency, rollover and reward systems remain compatible. Competitive online events are not implemented.

Validation on Godot 4.8 Linux: run the four headless suites (estate, progression, collection, game) before export. iOS signing, device acceptance, store sandbox products, and matching export templates still need to be configured. No paid functionality is simulated. The Energy panel is shown when a generator is tapped without energy, and awards up to 25 energy only after the real rewarded-ad callback. Ads are disabled until a configured SDK is available.

## Native CI verification on GitHub

A separate public-repository Linux workflow imports and runs all four suites in an isolated save directory. Its Android debug job attempts a Gradle export with matching Godot 4.8 templates, JDK 21, Android SDK and a temporary test keystore. The debug APK is not a store release and does not demonstrate a working store purchase. The workflow verifies the debug APK signature and retains it as a three-day test artifact, not a Play Store release. It does not publish packages or use paid runners. A temporary CI debug key differs between runs; uninstall an older CI debug APK if Android disallows updating it (which may remove its test save).

## iOS compile verification on GitHub

The native-ios-check workflow runs on standard macOS runners only if this repository remains public. It uses Godot 4.8 templates, runs the native suites, exports an Xcode project and attempts a device-target compile with signing explicitly disabled. The workflow uses the standard macOS 26 Intel runner after prior macOS jobs were cancelled before execution. It does not upload iOS artifacts, use paid runners, create a distribution IPA, access Apple credentials, or submit anything. A successful compile is not physical-device acceptance.

For an installable TestFlight build, configure the actual 10-character Apple Developer Team ID, matching App ID and an Apple Distribution certificate/provisioning profile (or authorized automatic signing). Set up the store products and native IAP plugin, and validate sandbox and physical-device acceptance. Do not commit certificates, passwords, API keys or provisioning credentials to GitHub. Do not substitute the unsigned compile placeholder for an actual team identifier. TestFlight submission and real store-sandbox verification require authorized access to the owner's Apple account.


### Native preview and sanctuary
New games start in an exact center 3×3 pocket; existing saved boards are not reset. Orders unlock up to two neighboring snow crates and add sanctuary points. The separate Mochi Animal Sanctuary event uses the cat item chain, event energy, and 48-hour milestone rewards. The Linux native CI captures genuine Godot game screens at an iPad-like viewport; this is a desktop render and not a physical iPad installation.
