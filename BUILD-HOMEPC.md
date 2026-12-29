# Home PC build and verification record

Home PC pairs a Windows setup companion with a custom RustDesk iPhone client. The official Windows RustDesk service stays unchanged. Use [HOMEPC.md](HOMEPC.md) for the phone and PC setup. The illustrations and iOS icon are original. The upstream source remains under its [AGPL-3.0 licence](LICENCE). The optional offline QR generator is [qrcode-generator 1.4.4](https://github.com/kazuhikoarase/qrcode-generator) under the [MIT licence](windows-setup/LICENSE-qrcode.txt).

Get the [unsigned test downloads and their matching source](https://github.com/N3moStudio/HomePC/releases/tag/homepc-1.5.5-test.2). Build 74 uses the matching Windows and iPhone sources on the same revision. Check the linked release notes for the run and package hashes.

## Build and test with GitHub Actions

The [Home PC workflow](https://github.com/N3moStudio/HomePC/actions/workflows/homepc-ios.yml) runs manually on the public `main` branch of `N3moStudio/HomePC`. Logs and artifacts are public. Use only fictional pairing data. Keep signing material, passwords, account details and device identifiers off GitHub.

1. Use `git clone --recurse-submodules https://github.com/N3moStudio/HomePC.git` for a local checkout. After pulling a later version, run `git submodule update --init --recursive` to restore the pinned common library.
2. The manual workflow uses [standard GitHub-hosted runners](https://docs.github.com/en/billing/concepts/product-billing/github-actions). All jobs require the public repository and branch above. No workflow runs automatically on push or pull request.
3. In **Actions**, choose **Home PC Windows and iPhone** and **Run workflow**. Windows 11 ARM64 and Windows Server 2022 x64 each test the native pairing window, compare the two QR renderers and check the executable architecture. Linux compares the decoded samples, passes the ARM64 result to Flutter, tests password handling and gestures, exercises the Rust TLS connection and checks the transport for the arm64 iOS target. Leave **Build the unsigned iPhone app** enabled to generate the native bridge in parallel with Windows. The Mac waits for the bridge and compatibility checks. It verifies the generated interfaces before compiling native libraries. Disable it for a shorter Windows and compatibility run.
4. The Mac job builds the actual iPhone app, checks the executable and bundle ID, then packages the unsigned IPA. A separate Mac starts the iPhone Simulator check as soon as Windows produces the fixture. It uses the Home PC screen, Swift channel and Windows sample with a simulated remote session. Run [Home PC iPhone Simulator](https://github.com/N3moStudio/HomePC/actions/workflows/ios-simulator.yml) on its own for a faster check using the same fictional name. It verifies manual pairing, name readback, Forget and the floating control callbacks. Status and desktop callbacks use test data. The simulator excludes the physical-device RustDesk library. Verify the final job status even if an artifact exists. Download **HomePC-Windows-ARM64** or **HomePC-Windows-x64** and **HomePC-unsigned** within three days. Compare the SHA-256 of the unsigned IPA with the checksum inside its ZIP using `Get-FileHash .\HomePC-unsigned.ipa -Algorithm SHA256`. No workflow uploads a signing certificate or publishes a release.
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

## Build 74 coverage

The Windows checks exercise the native window and the changes to the setup flow, including installer architecture and a simulated Serve command. The command test rejects a changed PC name, conflicting rules and unavailable listeners. It never configures the runner for remote access. The iPhone tests include the Windows QR payload, route filtering, bounded retries, drag cancellation, pointer gain, pinch and scroll classification, status refresh, view-only mode, lens drawing and toolbar interaction. A real iPhone is required to evaluate touch feel, haptics, biometric unlocking, camera use and Wi-Fi to cellular handoff.

### Build 74 results

The released packages use [revision 1471fe2](https://github.com/N3moStudio/HomePC/commit/1471fe201c4fd4f71dc34342500f6027ebd3793c). The guide and screenshots on this page were updated separately. Use [the current quick start](docs/homepc/HomePC-ARM64-Setup.pdf).

| GitHub job | What passed |
| --- | --- |
| [Windows 11 ARM64](https://github.com/N3moStudio/HomePC/actions/runs/52422023939/job/162160094824) and [Windows x64](https://github.com/N3moStudio/HomePC/actions/runs/52422023939/job/162160094454) | Seven Windows tests per architecture, 15 configuration rejections per architecture and identical decoded pairing payloads. Independent local builds reproduced both executables byte for byte. |
| [Connection and Home PC checks](https://github.com/N3moStudio/HomePC/actions/runs/52422023939/job/162160685286) | Five transport tests, an arm64 iPhone target check and 19 Home PC Flutter tests. |
| [iPhone 17 Pro simulator](https://github.com/N3moStudio/HomePC/actions/runs/52422023939/job/162160685503) | Used the Windows ARM64 fixture for manual pairing, read and removed the name through the native iOS storage channel and checked the floating controls. |
| [Full Flutter suite and Windows rendering](https://github.com/N3moStudio/HomePC/actions/runs/52422997188) | 222 Flutter tests passed and one web-only test was skipped. The painted ARM64 QR panel matched the PowerShell output. |
| [Unsigned IPA](https://github.com/N3moStudio/HomePC/actions/runs/52422023939) | The build checked out the same source and used the original generated bindings and pairing sample. The IPA, app identifier, build number, arm64 device binaries and SHA-256 were verified. |

[A separate Linux job](https://github.com/N3moStudio/HomePC/actions/runs/52434673715) downloaded the public release without credentials, verified the published hashes and both Windows executable types, and checked all three arm64 iPhone binaries using LLVM. An earlier Intel Mac build compiled successfully but stopped before upload because its temporary architecture check had the arguments in the wrong order. The published IPA comes from the successful main workflow. The [corrected Xcode check](https://github.com/N3moStudio/HomePC/actions/runs/52434231982/job/162201134411) verified its package digest, device metadata and all three arm64 binaries on a second Mac.

Release packages and checksums are on the [build 74 download page](https://github.com/N3moStudio/HomePC/releases/tag/homepc-1.5.5-test.2). The sample tests do not establish on-device latency or biometric performance.

## Historical GitHub checks for build 73

The [Windows ARM64 and x64 run](https://github.com/N3moStudio/HomePC/actions/runs/52227877103) used [revision a14cf45](https://github.com/N3moStudio/HomePC/commit/a14cf45d995b5c6bcc64a0643945e31b3c4276fd). The iPhone client is unchanged across these runs. The original [Windows and iPhone workflow](https://github.com/N3moStudio/HomePC/actions/runs/52217262670) used [source 24ad124](https://github.com/N3moStudio/HomePC/commit/24ad12475284ad03e21e7696c55f221704a689e6). The [standalone simulator workflow](https://github.com/N3moStudio/HomePC/actions/runs/52218951285) used [revision 725877f](https://github.com/N3moStudio/HomePC/commit/725877f8fc8745cdb59a727485fd8f28fd14ab6b), which changed only the workflow and its documentation.

| Runner and job | Verified result |
| --- | --- |
| [Windows 11 ARM64](https://github.com/N3moStudio/HomePC/actions/runs/52227877103/job/161508626962) | Confirmed native Windows Arm64, a native Go toolchain and an ARM64 PE executable (0xAA64). Five native tests passed, including opening the pairing window. The PowerShell checks rejected 15 invalid configurations. |
| [Windows Server 2022 x64](https://github.com/N3moStudio/HomePC/actions/runs/52227877103/job/161508627213) | Repeated the same tests with a native x64 toolchain. The x64 and ARM64 packages both matched local builds byte for byte using Windows line endings. |
| [ARM64 compatibility checks](https://github.com/N3moStudio/HomePC/actions/runs/52227877103/job/161509059625) | The decoded codes on both CPU architectures were identical. All 11 Flutter tests and five Rust checks passed with the ARM64 sample. |
| [Windows ARM64 to iPhone 17 Pro simulator](https://github.com/N3moStudio/HomePC/actions/runs/52230934619/job/161518370245) | Passed on macOS 15. The job verified the checksum of the Windows 11 ARM64 pairing sample, used it in the iPhone app and read back and deleted the PC name through the real Swift channel. The remote desktop was simulated. [Revision 4910d70](https://github.com/N3moStudio/HomePC/commit/4910d7027c9a13952174cac261568c11bf706e1a) added a temporary test workflow to the same app code. |
| [Original Windows Server 2022](https://github.com/N3moStudio/HomePC/actions/runs/52217262670/job/161474718342) | Opened the native pairing window. Five tests and 15 invalid configuration checks passed. The Windows app and PowerShell helper produced the same QR payload. A local build from a Windows line-ending checkout reproduced the hosted EXE byte for byte. |
| [Ubuntu 24.04](https://github.com/N3moStudio/HomePC/actions/runs/52217262670/job/161475096848) | Tested the Windows payload in Flutter. Eleven Flutter tests and five Rust transport tests passed. The transport type-checked for arm64 iOS. |
| [Ubuntu 22.04](https://github.com/N3moStudio/HomePC/actions/runs/52217262670/job/161474718525) | Generated the six Rust, Dart and header files. The same outputs were used for local and Mac checks. |
| [iPhone 17 Pro simulator on macOS 15](https://github.com/N3moStudio/HomePC/actions/runs/52218951285/job/161480097536) | Xcode built the test app. It paired the sample name, read it back across the native Swift channel and forgot it. This test uses a simulated desktop session and stores no password. |
| [macOS 26 arm64 device build](https://github.com/N3moStudio/HomePC/actions/runs/52217262670/job/161477401157) | Built the unsigned iOS 15+ IPA. The app and both Flutter frameworks have arm64 device binaries. The follow-up simulator step in this first workflow timed out after 15 minutes. The artifact was produced before that step. |
| [Repeat device build on macOS 26 arm64](https://github.com/N3moStudio/HomePC/actions/runs/52226217775/job/161505858585) | Passed every step, including compilation for iPhone and upload of the unsigned IPA. The simulator now runs in a separate job. |
| [Separate device and simulator jobs](https://github.com/N3moStudio/HomePC/actions/runs/52226217775) | The revised workflow gives the simulator its own macOS 15 runner and 25 minutes. It can start as soon as Windows produces the QR fixture. |

Only the tests use the fictional host. Real pairing requires the name of your PC, the Tailscale configuration and a RustDesk password. The checks above used no personal signing material.

## Historical local verification for build 73

- Compared the two iPhone builds. All 189 file paths, executable permissions and property lists matched. The 21 native binaries had the same architecture, target platform and linked dependencies. The contents of 187 files matched byte for byte. The compiled Runner and App framework differed. The release keeps the first IPA with SHA-256 `31b0499bcdf71c3ca59eae4b6b2e9ade564d6e63aac96c77a8aad513dfe6125d`.
- Decoded the download QR in the original build 73 guide at two resolutions. It points to the public IPA download. The private pairing code is generated separately on Windows. Downloaded the five public release files and verified their SHA-256 hashes.
- Cross-compiled the x64 Windows GUI and ran the Windows test executable under Wine 10. Its five top-level tests passed, including opening the window, displaying sample pairing data and reading listener metadata. This is compatibility testing on Linux. A physical Windows session still needs verification.
- Tested the PowerShell helper with simulated Windows and Tailscale results. It rejected 15 bad configurations, including a second public port forwarding to the same local listener. Independently decoded the native and PowerShell QR images. The identical synthetic payload was passed to Flutter. An independent decoder also read the QR pixels from a screenshot of the Windows pairing window under Wine using sample data.
- Eleven Flutter tests passed with the decoded Windows fixture, mocked credentials and simulated remote callbacks. Tests cover name validation, scan/manual input, gesture handling, conditional saving, a failed profile read, a double tap, cancelled or late biometric approval, rejection, retry and Forget. Separate layout checks covered four screen sizes in portrait or landscape, three text scales and both pairing states. None of these invoked real biometrics or a camera.
- In a simulated 568 × 320 landscape view at double text size, the old scanner asked for a 250-point square in just 40 points of height. The new view puts scrollable instructions beside the camera and fits its square inside the preview. The name reminder stays in the form so it cannot cover Connect. With simulated camera events, the Windows sample filled in the name without starting a connection. Only tapping Connect started the simulated session. Separate checks covered a rejected code, a duplicate scan and switching to manual entry after denying camera access.
- A pointer move 16 ms after a two-finger swipe went missing before the gesture reset fix. The regression test now receives the move immediately after both fingers lift.
- Measured Windows diagnostic latency in Wine 10. A synthetic Tailscale command took 180 ms per request, with 12 runs of each version. Median wall time fell from 453.5 to 228 ms after running both status calls and local listener detection concurrently. The companion now requests only local status. This benchmark measures the setup checks. It does not predict desktop frame rate, internet performance or connection latency.
- Dart analysis passed on the Home PC files and touch recognizer. The broader integration check against the exact GitHub-generated interface reported 16 informational notices and no errors or warnings. The iOS-targeted Dart kernel compiled with that interface. All 11 Flutter tests also passed using the Windows runner’s sample.
- Five Rust tests passed using the production transport. The client rejected a certificate name mismatch on loopback and accepted the Windows test name. RustDesk’s pinned framing library exchanged requests and synthetic 64 byte, 16 KiB and 1 MiB messages over the verified stream. A simulated stalled IP family yielded to the other family after a 250 ms head start. The iOS dialer filters both families and verifies TLS only on the winning socket. Rust 1.85.1 type-checked the transport for arm64 iOS. No live remote desktop was involved.
- Swift 6.0.3 parsed the iOS delegates. The property lists, icons, workflow syntax, upstream patches and simulator project preparation were checked locally.
- Physical testing is still needed for local signing, camera access, biometric cancellation, Keychain password storage, a real Windows desktop and cellular reconnection. The simulator test covers name storage only. Network interruption uses RustDesk’s existing retry handling. The PC must stay awake.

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

Build 74 extends the regression surface below.

| Files | What to verify |
| --- | --- |
| flutter/pubspec.yaml and flutter/lib/main.dart | Build number 74 and the iOS-only saved-PC reachability check. |
| flutter/lib/mobile/home_pc/{home,scan,style,link,controls,gestures}.dart | Light and dark layout, QR entry, backgrounding, status timers, drag targets and frame magnification. |
| flutter/lib/mobile/pages/remote_page.dart and flutter/lib/mobile/widgets/gesture_help.dart | Floating controls, trackpad and touch mode, session settings and keyboard visibility. Other platforms retain the bottom toolbar. |
| flutter/lib/common/widgets/{gestures,remote_input}.dart | Pointer timing, click feedback, cancellation and release of held taps. The new gesture cleanup is enabled for the iPhone session. |
| flutter/lib/models/model.dart | Retry only recognized iOS network errors, cancel timers on success or exit and preserve authentication prompts. |
| windows-app/{main_windows,draw_windows,detect_windows,pairing,setup}.go | Theme, rechecking, local approval, CLI arguments and QR compatibility. Existing PowerShell setup remains available. |
| flutter/test/home_pc*_test.dart, windows-app/*_test.go, homepc-tests/iphone/simulator.sh, .github/workflows/{homepc-ios,ios-simulator}.yml | Run the new regressions on both Windows architectures and the Flutter client, analyze the reconnect model and allow for simulator startup. |

The following table covers the earlier RustDesk integration.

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

In the ARM64 update, `windows-app/main_windows.go` adds the correct installer names to the guide for ARM64 PCs. The x64 setup dialog remains unchanged. The Windows build matrix in `.github/workflows/homepc-ios.yml` verifies both PE architectures and sends the ARM64 sample to the phone tests. The separate simulator workflow lets the pairing test run independently of the device build.

The release checkout includes the manual public build workflow, its simulator workflow and a reusable Linux bridge job. The latter has a single Flutter target, pinned actions, disabled caching and short artifact retention. All remaining Home PC code, tests and setup files are additions. The RustDesk Windows service and the shared RustDesk protocol are unchanged.
