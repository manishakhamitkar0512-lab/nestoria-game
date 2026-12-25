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

The iOS preset uses the same bundle identifier as Android, `com.nestoria.littledreams`. Export on macOS with Xcode, matching Godot templates, the Apple Developer team and a provisioning profile. Build the [official InAppStore plugin](https://github.com/godot-sdk-integrations/godot-ios-plugins/tree/master/plugins/inappstore) against the same Godot 4 engine version. Use its documented `generate_xcframework.sh inappstore release_debug 4.0` and `generate_xcframework.sh inappstore release 4.0` commands. Install both variants together with the plugin descriptor under `res://ios/plugins/inappstore`, then enable InAppStore in the iOS export preset.

Configure two non-consumable store products. Use `nestoria_lantern_collection` for the island decoration and `nestoria_deluxe_pass` for the bonus rewards in the five-day merge challenge. The shop uses the localized storefront price. A successful native purchase or restore unlocks the lantern placement on the island. With no store connection, the purchase control is disabled.

Device acceptance requires testing touch and safe areas on Android and iOS, timing the board on representative hardware, checking the restoration and order curve over extended sessions, and validating purchase, cancellation, pending payment, acknowledgement, and restore with the store sandbox accounts. Physical-device and store-sandbox acceptance is still pending.

## Rewarded ads

Native builds can use the Poing Studios Godot AdMob plugin (GDScript v5). Install the addon, configure its mobile app IDs and consent flow, and set the configured ad-unit IDs through `nestoria/ads/rewarded_android` and `nestoria/ads/rewarded_ios` in Godot Project Settings. Keep these settings blank until the mobile build is ready to request ads. Verify the reward callback with test ad units before enabling production units. The game credits gems only after the SDK reports an earned reward. Browser previews show the bonus panel with the ad button disabled.


## Native challenge integration

The Main Menu now includes Special Events and Smiley Exchange. Special Events uses a separate 6×7 board and rotates across Snowberry Bakery, Starlight Workshop and Seaglass Regatta every 48 hours. Merge items on the main board or fulfill orders to earn Event Energy; event-board merges consume only Event Energy. Earn gems by discovering higher-level items, including unclaimed discoveries carried into the next rotation. Orders also grant Smileys, exchangeable for level-two items on the main board. Existing saves default to zero of both currencies. The five-day challenge now also has a dedicated 42-cell playable board; its merges advance the active daily reward goal. The original main-board progress and store-gated Deluxe rewards remain supported. Frosty Challenge is a separate 48-hour solo score challenge with milestone rewards and carryover. It is intentionally not represented as online competition.

The native project now imports 21 existing original illustrated festival props and character backgrounds from the phaser-game directory. The original 21-asset seasonal atlas adds January Kite Festival, Ganesh Celebration and Dussehra Garland Fair. Each has its own generator artwork, six distinct merge items, title and selection labels. During January, August–September and October respectively, these seasonal editions alternate with ordinary 48-hour boards. These are game season windows, not exact dates for movable religious holidays. The existing save, currency, rollover and reward systems remain compatible. Competitive online events are not implemented.

Validation on Godot 4.8 Linux: run the four headless suites (estate, progression, collection, game) before export. iOS signing, device acceptance, store sandbox products, and matching export templates still need to be configured. No paid functionality is simulated. The Energy panel is shown when a generator is tapped without energy, and awards up to 25 energy only after the real rewarded-ad callback. Ads are disabled until a configured SDK is available.

## Native CI verification on GitHub

A separate public-repository Linux workflow imports and runs all four suites in an isolated save directory. Its Android debug job attempts a Gradle export with matching Godot 4.8 templates, JDK 21, Android SDK and a temporary test keystore. The debug APK is not a store release and does not demonstrate a working store purchase. The workflow does not publish packages or use paid runners.

## iOS compile verification on GitHub

The native-ios-check workflow runs on standard macOS runners only if this repository remains public. It uses Godot 4.8 templates, runs the native suites, exports an Xcode project and attempts a device-target compile with signing explicitly disabled. It does not upload artifacts, incur paid runner charges, create a distribution IPA, access Apple credentials, or submit anything. A successful compile is not physical-device acceptance.

For an installable TestFlight build, configure the actual 10-character Apple Developer Team ID, matching App ID and an Apple Distribution certificate/provisioning profile (or authorized automatic signing). Set up the store products and signed native IAP plugin separately. Do not commit certificates, passwords, API keys or provisioning credentials to GitHub. Do not substitute the unsigned compile placeholder for an actual team identifier. TestFlight submission and real store-sandbox verification require authorized access to the owner's Apple account.
