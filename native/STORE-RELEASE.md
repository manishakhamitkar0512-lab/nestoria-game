# Nestoria release readiness (2027-01-02)

## Apple registration
- Store-facing title: Nestoria: House of Dreams (the short title Nestoria was unavailable).
- Bundle ID: com.nestoria.littledreams (registered in Apple Developer and selected in App Store Connect).
- App Store Connect app ID: 6855285154; version draft 1.0, Prepare for Submission.
- SKU: NESTORIA-IOS-001.
- Draft promotional text, description, keywords, copyright and no sign-in requirement saved. Manual release selected so no public release occurs accidentally.
- Existing Merge: Mystery Island app record is untouched.
- No signed build has been uploaded yet.

## Verified prior build
Commit f3e336871b365555392c34635fe442d2f4ecc3e0: Android debug export and all four automated Godot suites passed; unsigned iOS device compile with StoreKit 2 passed. The unsigned compile is not an installation or App Store submission.

## Release gates
1. Verify an authorized build service with free remaining build minutes. Reuse an existing Apple signing certificate and App Store Connect integration if available; otherwise use secure, least-privilege credential setup. Never commit a distribution private key, provisioning credential, or App Store Connect private key to this public repository.
2. Generate an Apple distribution provisioning profile for this bundle ID, sign a release archive on macOS with Xcode and export the IPA. Version must match the chosen App Store draft (or update the draft accordingly); use an incremented build number. Run the tested native suites before archiving.
3. Upload the signed archive for internal TestFlight testing. Verify Apple processing, physical iPad touch, save/resume, audio, and complete playthrough. This is distinct from public App Store release.
4. Complete approved feature and artwork requirements, support/privacy URLs, age rating, accessibility and encryption disclosures, original app screenshots, and correct storefront configuration, including product identities and sandbox purchase/restore if enabled. Do not declare unverified compliance or enable tracking/ads in a release without an SDK and disclosure audit.
5. Submit for review only after those gates pass. Provide truthful store metadata and do not mark the game fully complete while any mandatory gate remains open. 
6. Google Play separately requires a developer account, release signing/upload key, signed Android App Bundle, data safety and track testing. The debug APK is not a Play Store release.

Support issues: https://github.com/manishakhamitkar0512-lab/nestoria-game/issues
