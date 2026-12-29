#!/usr/bin/env bash
# Exercise the real iOS host and home page without loading the device-only
# RustDesk static archive into a simulator. The remote session is a test stub.
set -euo pipefail
project="$(cd "$(dirname "$0")"/../.. && pwd)"
sample="$(cat "$1")"
[[ "$sample" == 'homepc-v1:atlas.tail123.ts.net' ]] || exit 1
work="$(mktemp -d "${RUNNER_TEMP:-/tmp}/homepc-test.XXXXXX")"
cd "$work"
flutter create --platforms=ios --org app.homepc --ios-language swift --no-pub homepc_fixture
cd homepc_fixture
cat > pubspec.yaml <<'YAML'
name: flutter_hbb
publish_to: none
version: 1.0.0+1
environment:
  sdk: ">=3.5.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
  qr_code_scanner: 1.0.1
dev_dependencies:
  flutter_test:
    sdk: flutter
  integration_test:
    sdk: flutter
flutter:
  uses-material-design: true
YAML
mkdir -p lib/mobile integration_test
cp -R "$project/flutter/lib/mobile/home_pc" lib/mobile/
cp "$project/flutter/test/home_pc_test.dart" test/
cp "$project/flutter/ios/Runner/Info.plist" ios/Runner/
cp "$project/flutter/ios/Podfile" ios/
python3 - "$project" <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1]) / "flutter/ios/Runner"
app = (src / "AppDelegate.swift").read_text()
# Remove only the two references that pull in RustDesk's physical-device library.
for symbol in ["dummy_method_to_enforce_bundling();", "session_get_rgba(nil, 0);"]:
    assert app.count(symbol) == 1
    app = app.replace(symbol, "")
Path("ios/Runner/AppDelegate.swift").write_text(app + "\n" + (src / "SceneDelegate.swift").read_text())
pbx = Path("ios/Runner.xcodeproj/project.pbxproj")
pbx.write_text(pbx.read_text().replace("IPHONEOS_DEPLOYMENT_TARGET = 12.0;", "IPHONEOS_DEPLOYMENT_TARGET = 15.0;"))
PY
cat > integration_test/pairing_test.dart <<'DART'
import 'package:integration_test/integration_test.dart';
import '../test/home_pc_test.dart' as home;
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  home.registerSimulatorFlow(const String.fromEnvironment('WINDOWS_PAIRING'));
}
DART
flutter pub get
dart analyze integration_test/pairing_test.dart test/home_pc_test.dart lib/mobile/home_pc
if [[ "${2:-}" == "--prepare-only" ]]; then
  echo "Staged simulator fixture in $PWD"
  exit 0
fi
device=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
print(next(d["udid"] for platform, entries in reversed(list(devices.items()))
           if "iOS-" in platform for d in entries if d["name"].startswith("iPhone") and d["isAvailable"]))')
xcrun simctl bootstatus "$device" -b
flutter test --timeout 2x --no-pub -d "$device" --dart-define="WINDOWS_PAIRING=$sample" integration_test/pairing_test.dart
