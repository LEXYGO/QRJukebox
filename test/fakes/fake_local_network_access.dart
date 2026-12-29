import 'package:qr_jukebox/services/local_network_access.dart';

class FakeLocalNetworkAccess implements LocalNetworkAccess {
  LocalNetworkResult result = LocalNetworkResult.ok;
  int calls = 0;

  @override
  Future<LocalNetworkResult> ensureFor(Uri url) async {
    calls++;
    return result;
  }
}