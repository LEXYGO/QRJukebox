import 'dart:io';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/local_network_access.dart';

class AndroidLocalNetworkAccess implements LocalNetworkAccess {
  static const _platform = MethodChannel('com.lennardhanss/platform');

  @override
  Future<LocalNetworkResult> ensureFor(Uri url) async {
    if (!Platform.isAndroid) return LocalNetworkResult.ok;

    final sdk = await _platform.invokeMethod<int>('getSdkInt') ?? 0;
    if (sdk < 37 || !await _isLocal(url.host)) return LocalNetworkResult.ok;

    final status = await Permission.accessLocalNetwork.request();
    if (status.isGranted) return LocalNetworkResult.ok;
    return status.isPermanentlyDenied
        ? LocalNetworkResult.permanentlyDenied
        : LocalNetworkResult.denied;
  }

  Future<bool> _isLocal(String host) async {
    if (host.toLowerCase().endsWith('.local')) return true;
    try {
      final targets = await InternetAddress.lookup(host);
      final own = [
        for (final i in await NetworkInterface.list(type: InternetAddressType.IPv6))
          ...i.addresses,
      ];
      return targets.any((a) => _isLocalAddress(a, own));
    } on SocketException {
      return false;
    }
  }

  bool _isLocalAddress(InternetAddress address, List<InternetAddress> own) {
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      return b[0] == 10 ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 169 && b[1] == 254) ||
          (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
          (b[0] >= 224 && b[0] <= 239) ||
          b.every((x) => x == 255);
    }
    if (b[0] == 0xff || (b[0] & 0xfe) == 0xfc) return true; // Multicast, ULA
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true; // Link-Local
    // Globale IPv6 im eigenen /64 (Näherung für "direkt verbunden")
    return own.any((o) =>
        List.generate(8, (i) => o.rawAddress[i] == b[i]).every((same) => same));
  }
}