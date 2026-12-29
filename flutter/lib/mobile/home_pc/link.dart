import 'dart:async';
import 'dart:io';
import 'access.dart';

enum PcLink { online, offline, unverified }

bool isPrivateRoute(InternetAddress address) {
  final b = address.rawAddress;
  if (b.length == 4) return b[0] == 100 && b[1] >= 64 && b[1] <= 127;
  return b.length == 16 &&
      b[0] == 0xfd &&
      b[1] == 0x7a &&
      b[2] == 0x11 &&
      b[3] == 0x5c &&
      b[4] == 0xa1 &&
      b[5] == 0xe0;
}

// Test only the saved Tailscale Serve endpoint. No RustDesk login is sent.
Future<PcLink> checkPcLink(String name) async {
  if (pcName(name) != name) return PcLink.offline;
  const limit = Duration(seconds: 3);
  final seen = <InternetAddressType>{};
  try {
    final ips = await InternetAddress.lookup(name).timeout(limit);
    for (final ip in ips.where(isPrivateRoute)) {
      if (!seen.add(ip.type)) continue;
      RawSocket? tcp;
      RawSecureSocket? tls;
      try {
        tcp = await RawSocket.connect(ip, 8443, timeout: limit);
        if (!isPrivateRoute(tcp.address) ||
            !isPrivateRoute(tcp.remoteAddress)) {
          continue;
        }
        tls = await RawSecureSocket.secure(tcp, host: name).timeout(limit);
        return PcLink.online;
      } on HandshakeException {
        return PcLink.unverified;
      } on SocketException {
        continue;
      } on TimeoutException {
        continue;
      } finally {
        (tls ?? tcp)?.close();
      }
    }
  } on SocketException {
    return PcLink.offline;
  } on TimeoutException {
    return PcLink.offline;
  }
  return PcLink.offline;
}

// Reuse the current session only for short network interruptions. An explicit
// rejection, a certificate error or leaving the app ends the retry sequence.
int? retryDelay(String type, String title, String text, int attempt) {
  const delays = [1, 2, 4, 6, 8, 8, 8];
  if (type != 'error' ||
      title != 'Connection Error' ||
      attempt < 0 ||
      attempt >= delays.length) return null;
  final s = text.toLowerCase();
  const transient = [
    'timeout',
    'timed out',
    'connection reset',
    'reset by the peer',
    'broken pipe',
    'network is unreachable',
    'network is down',
    'connection refused',
    'no route to host',
    'check tailscale,',
    'check that the pc is awake',
    'connection aborted',
    'network connection was lost',
    'connection closed unexpectedly',
    'not connected to the internet'
  ];
  const blocked = [
    'password',
    'certificate',
    'could not verify',
    'denied',
    'permission',
    'authentication',
    'manually',
    'cancel',
    'blocked',
    'handshake',
    'not allowed',
    '2fa'
  ];
  if (blocked.any(s.contains) || !transient.any(s.contains)) return null;
  return delays[attempt];
}
