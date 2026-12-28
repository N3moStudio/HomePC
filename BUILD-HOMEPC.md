# Home PC build and verification record

Home PC pairs a Windows setup companion with a custom RustDesk iPhone client. The official Windows RustDesk service stays unchanged. Use [HOMEPC.md](HOMEPC.md) for the phone and PC setup. The illustrations and iOS icon are original. The upstream source remains under its [AGPL-3.0 licence](LICENCE). The optional offline QR generator is [qrcode-generator 1.4.4](https://github.com/kazuhikoarase/qrcode-generator) under the [MIT licence](windows-setup/LICENSE-qrcode.txt).

## Build and test with GitHub Actions

The [Home PC workflow](https://github.com/N3moStudio/HomePC/actions/workflows/homepc-ios.yml) runs manually on the public `main` branch of `N3moStudio/HomePC`. Logs and artifacts are public. Use only fictional pairing data. Keep signing material, passwords, account details and device identifiers off GitHub.

1. Use `git clone --recurse-submodules https://github.com/N3moStudio/HomePC.git` for a local checkout. After pulling a later version, run `git submodule update --init --recursive` to restore the pinned common library.
2. The manual workflow uses [standard GitHub-hosted runners](https://docs.github.com/en/billing/concepts/product-billing/github-actions). All jobs require the public repository and branch above. No workflow runs automatically on push or pull request.
3. In **Actions**, choose **Home PC Windows and iPhone** and **Run workflow**. Windows 11 ARM64 and Windows Server 2022 x64 each test the native pairing window, compare the two QR renderers and check the executable architecture. Linux compares the decoded samples and uses the ARM64 sample for downstream tests. Linux decodes the resulting pairing payload in the Flutter app, tests password handling and gestures, exercises the Rust TLS connection and checks the transport for the arm64 iOS target. Leave **Build the unsigned iPhone app** enabled to generate the native bridge in parallel with Windows. The Mac waits for the bridge and compatibility checks. It verifies the generated interfaces before compiling native libraries. Disable it for a shorter Windows and compatibility run.
4. The Mac job builds the actual iPhone app, checks the executable and bundle ID, then packages the unsigned IPA. A separate Mac starts the iPhone Simulator check as soon as Windows produces the fixture. It uses the Home PC screen, Swift channel and Windows sample with a simulated remote session. Run [Home PC iPhone Simulator](https://github.com/N3moStudio/HomePC/actions/workflows/ios-simulator.yml) on its own for a faster check using the same fictional name. It verifies manual pairing, name readback and Forget. The simulator excludes the physical-device RustDesk library. Verify the final job status even if an artifact exists. Download **HomePC-Windows-ARM64** or **HomePC-Windows-x64** and **HomePC-unsigned** within three days. Compare the SHA-256 of the unsigned IPA with the checksum inside its ZIP using `Get-FileHash .\HomePC-unsigned.ipa -Algorithm SHA256`. No workflow uploads a signing certificate or publishes a release.
5. Sign the unsigned app locally with an identity you control. Verify that [the provisioning profile](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles) covers your device and the bundle ID `app.homepc.personalclient`, or a suitable wildcard, and matches the certificate. Keep the signing key, profile and password private.
6. Confirm the app launches after reboot and after a same-identity update. Test camera permission, biometric cancellation, enrollment changes, Keychain deletion and reconnect before using a real password. A valid launch does not establish the safety of shared signing credentials.

## Reproduction details

| Component | Version |
| --- | --- |
| [RustDesk 1.5.5](https://github.com/rustdesk/rustdesk/tree/c8fcee54fa301850cbe22190e0c2dc38ba4f67bf) | c8fcee54fa301850cbe22190e0c2dc38ba4f67bf |
| [hbb_common](https://github.com/rustdesk/hbb_common/tree/4aa4ed26519b15ede45ca3fa5b955c687b4cd3ae) | 4aa4ed26519b15ede45ca3fa5b955c687b4cd3ae |
| Windows companion | Go 1.26.12, Windows ARM64 and x64 |
| Flutter / Dart for the app | 3.24.5 / 3.5.4 |
| Flutter for CI bridge / bridge generator | 3.22.3 / 1.80.1 |
| iOS target / Rust in CI | iOS 15 or later, aarch64-apple-ios / 1.75 |
| vcpkg | 9e593bb18ea69cc5095e012465dcd675a822ed0d |

The iPhone build generates the native bridge from this checkout using the pinned upstream tools. The Windows app source and build instructions are in [windows-app](windows-app/README.md). See [the workflow](.github/workflows/homepc-ios.yml) for exact commands. Use the lockfiles. The companion includes separate [third-party notices](windows-app/THIRD-PARTY.txt).

## Local verification

- Cross-compiled the x64 Windows GUI and ran the Windows test executable under Wine 10. Its five top-level tests passed, including opening the window, displaying sample pairing data and reading listener metadata. This is compatibility testing on Linux. A physical Windows session still needs verification.
- Tested the PowerShell helper with simulated Windows and Tailscale results. It rejected 15 bad configurations, including a second public port forwarding to the same local listener. Independently decoded the native and PowerShell QR images. The identical synthetic payload was passed to Flutter. An independent decoder also read the QR pixels from a screenshot of the Windows pairing window under Wine using sample data.
- Eleven Flutter tests passed with the decoded Windows fixture, mocked credentials and simulated remote callbacks. Tests cover name validation, scan/manual input, gesture handling, conditional saving, a failed profile read, a double tap, cancelled or late biometric approval, rejection, retry and Forget. Separate layout checks covered four screen sizes in portrait or landscape, three text scales and both pairing states. None of these invoked real biometrics or a camera.
- In a simulated 568 × 320 landscape view at double text size, the old scanner asked for a 250-point square in just 40 points of height. The new view puts scrollable instructions beside the camera and fits its square inside the preview. The name reminder stays in the form so it cannot cover Connect. With simulated camera events, the Windows sample filled in the name without starting a connection. Only tapping Connect started the simulated session. Separate checks covered a rejected code, a duplicate scan and switching to manual entry after denying camera access.
- A pointer move 16 ms after a two-finger swipe went missing before the gesture reset fix. The regression test now receives the move immediately after both fingers lift.
- Measured Windows diagnostic latency in Wine 10. A synthetic Tailscale command took 180 ms per request, with 12 runs of each version. Median wall time fell from 453.5 to 228 ms after running both status calls and local listener detection concurrently. The companion now requests only local status. This benchmark measures the setup checks. It does not predict desktop frame rate, internet performance or connection latency.
- Dart analysis passed on the Home PC files and touch recognizer. An isolated preflight against the [newer upstream generated Dart interface](https://github.com/rustdesk/rustdesk/commit/40ea1d3e4301e3fbefced8956a9c2bebb19d4c5c) reported 16 informational notices in existing integration files and no errors. The iOS-targeted release Dart kernel compiled in that folder. That interface contains extra methods. It is excluded from these packages. The exact bridge, Apple native linker and signed app still need the Mac build and on-device testing.
- Five Rust tests passed using the production transport. The client rejected a certificate name mismatch on loopback and accepted the Windows test name. RustDesk’s pinned framing library exchanged requests and synthetic 64 byte, 16 KiB and 1 MiB messages over the verified stream. A simulated stalled IP family yielded to the other family after a 250 ms head start. The iOS dialer filters both families and verifies TLS only on the winning socket. Rust 1.85.1 type-checked the transport for arm64 iOS. No live remote desktop was involved.
- Swift 6.0.3 parsed the iOS delegates. The property lists, icons, workflow syntax, upstream patches and simulator project preparation were checked locally.
- Still pending are a hosted Actions run, Xcode build, iOS Simulator, signing, camera, Keychain, physical Windows and iPhone checks, and a live cellular Tailscale connection. The gestures are uncalibrated on hardware. Network interruption uses RustDesk's existing retry handling. No wake-from-off support is included.

## Reproduce the compatibility checks

Use the pinned versions above and initialize the common submodule when working from Git. The desktop tests require Go and the QR comparison also uses Node.js 22 and PowerShell 7. The transport check requires Linux, Rust 1.85.1 with the arm64 iOS target, a C compiler, pkg-config and OpenSSL headers. From the project root run the following commands in Bash. The sample data represents a fictional PC.

```bash
set -euo pipefail
out=$(mktemp -d)
export HOMEPC_QR_OUT="$out/pc.png" HOMEPC_PAIRING_FILE="$out/pairing.txt"
(cd windows-app && go mod verify && go vet ./... && go test -count=1 ./...)
npm ci --prefix windows-setup/test --ignore-scripts --no-audit --no-fund
pwsh -NoProfile -File windows-setup/test-pairing.ps1 -AppQrPath "$HOMEPC_QR_OUT" -OutputPath "$HOMEPC_PAIRING_FILE"
bash homepc-tests/transport/check.sh
cd flutter
flutter pub get --enforce-lockfile
dart analyze lib/common/widgets/gestures.dart lib/mobile/home_pc test/home_pc_test.dart test/home_pc_touch_test.dart
flutter test --no-pub test/home_pc_test.dart test/home_pc_touch_test.dart -r expanded
```

## Existing code paths changed

| Files in the upstream project | Why the path changes |
| --- | --- |
| Cargo.toml, Cargo.lock, src/client.rs | Add the existing native TLS library as a direct iOS dependency. Route the iOS desktop connection through a name-verified TLS stream on port 8443. Leave other platforms and connection types on their original path. |
| flutter/lib/main.dart | Open the single-PC screen on iOS and wait for the remote route to finish. Skip the general deep-link entry point, account and address-book startup work and public RustDesk software update probe. |
| flutter/lib/models/native_model.dart | Suppress the device identifier, device name and local directory debug print on iOS. |
| src/flutter.rs and src/flutter_ffi.rs | Skip iOS last-address history before login, reduce iOS log verbosity and skip the unused rendezvous NAT test on startup. |
| flutter/lib/common/widgets/toolbar.dart | Hide the Windows password storage menu on iOS. Windows credentials stay separate. |
| flutter/lib/common/widgets/dialog.dart | Preserve the iOS RustDesk password exactly as typed. The checkbox requests biometric saving. Disable the standard remember flag for this login and discard rejected passwords before an approval can arrive. |
| flutter/lib/mobile/pages/remote_page.dart | Use the first image as the save signal and close sessions when iOS backgrounds the app. |
| flutter/lib/common/widgets/gestures.dart | Clear the stale finger count when all pointers lift on the iPhone control surface. The gesture flag lives with the recognizer so touches can be tested without the native bridge. Existing imports still see the same flag. |
| flutter/lib/common/widgets/remote_input.dart, flutter/lib/mobile/widgets/gesture_help.dart | Classify a vertical two-finger swipe as a Windows wheel action, keep pinch and pan separate and display the matching instructions. |
| flutter/ios/Runner/SceneDelegate.swift | Register the Keychain channel, cancel pending unlocks in the background and cover the screen when inactive. |
| flutter/ios/Runner.xcodeproj/project.pbxproj, Runner/Info.plist, Runner/Runner.entitlements and Runner/Assets.xcassets/AppIcon.appiconset inside flutter/ios | Give the app a distinct identity and icons, describe private network and biometric use, drop the obsolete DT_TOOLCHAIN_DIR library path, remove the original signing team, URL registration, file sharing, push and Wi-Fi entitlements. |

The release checkout includes the manual public build workflow, its simulator workflow and a reusable Linux bridge job. The latter has a single Flutter target, pinned actions, disabled caching and short artifact retention. All remaining Home PC code, tests and setup files are additions. No Windows host code or shared RustDesk protocol definition was changed.
