import 'package:flutter/services.dart';

class DeepLinkService {
  static const _platform = MethodChannel('com.lennardhanss/deep_link');

  /// Listens to incoming deep links while the app is running.
  void listen({required void Function(String url) onDeepLink}) {
    _platform.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final uri = call.arguments as String?;
        if (uri != null && uri.isNotEmpty) {
          onDeepLink(uri);
        }
      }
    });
  }

  /// Fetches the initial deep link if the app was launched cold via a deep link.
  Future<String?> getInitialUri() async {
    try {
      return await _platform.invokeMethod<String>('getInitialUri');
    } catch (_) {
      return null;
    }
  }
}
