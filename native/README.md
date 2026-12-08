# Nestoria · The House of Little Dreams

Open this directory as a Godot 4.7.2 project. The repository root retains the earlier browser prototype. The Godot app uses its own save format and progresses through three illustrated story scenes, five merge chains, eight restoration milestones and recurring orders.

## Automated checks

Run from this directory.

```sh
godot --headless --editor --import --quit
godot --headless --script res://tests/estate_test.gd
godot --headless --script res://tests/progression_test.gd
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

Configure `nestoria_lantern_collection` as a non-consumable island decoration in both stores. The shop uses the localized storefront price. A successful native purchase or restore unlocks the lantern placement on the island. With no store connection, the purchase control is disabled.

Device acceptance requires testing touch and safe areas on Android and iOS, timing the board on representative hardware, checking the restoration and order curve over extended sessions, and validating purchase, cancellation, pending payment, acknowledgement, and restore with the store sandbox accounts. Physical-device and store-sandbox acceptance is still pending.
