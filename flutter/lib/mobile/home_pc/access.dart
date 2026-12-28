import 'package:flutter/services.dart';

// Only the display name is entered in Home PC. No arbitrary URLs, ports or
// RustDesk relay directives are allowed through the personal launch flow.
String? pcName(String input) {
  final name = input.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  final labels = name.split('.');
  final valid = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  return labels.length == 4 &&
          labels[2] == 'ts' &&
          labels[3] == 'net' &&
          labels.take(2).every(valid.hasMatch)
      ? name
      : null;
}

class HomeAccess {
  static const channel = MethodChannel('homepc/credentials');
  String? host;
  bool protected = false;
  bool touchID = false;
  String? _pending;
  bool _manual = false;
  bool _active = false;
  String? message;

  String get id => '$host:8443';

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      throw PlatformException(code: 'unavailable');
    }
  }

  Future<void> load() async {
    final profile = await _call<Object>('load');
    if (profile != null &&
        (profile is! Map ||
            profile['host'] is! String ||
            pcName(profile['host']) != profile['host'] ||
            profile['protected'] is! bool)) {
      throw PlatformException(code: 'invalid_profile');
    }
    final saved = profile as Map?;
    host = saved?['host'];
    touchID = saved?['touchID'] == true;
    protected = saved?['protected'] == true;
  }

  Future<String?> begin(String name) async {
    if (_active || pcName(name) != name || (host != null && host != name)) {
      throw StateError('Invalid connection');
    }
    _active = true;
    host = name;
    if (!protected) return null;
    final secret = await _call<String>('unlock', name);
    if (secret == null || secret.isEmpty) {
      throw PlatformException(code: 'unavailable');
    }
    return secret;
  }

  void manualLogin(String password, bool save) {
    if (!_active) return;
    _manual = true;
    _pending = save && password.isNotEmpty ? password : null;
  }

  // A rejected password or a cancelled attempt must never replace the Keychain item.
  Future<void> onFrame(String peer) async {
    if (!_active || id != peer) return;
    final save = _manual || !protected;
    final secret = _pending;
    end();
    if (!save) return;
    try {
      await _call<void>('save', {'host': host, 'secret': secret});
    } on PlatformException {
      message =
          'Could not save the login. Check your biometrics and device passcode.';
    }
  }

  void end() {
    _active = false;
    rejectPassword();
  }

  void rejectPassword() {
    _manual = false;
    _pending = null;
  }

  Future<void> forget() async {
    await _call<void>('forget');
    host = null;
    protected = false;
    message = null;
    end();
  }
}

final homeAccess = HomeAccess();
