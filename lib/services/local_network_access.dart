enum LocalNetworkResult { ok, denied, permanentlyDenied }

abstract class LocalNetworkAccess {
  Future<LocalNetworkResult> ensureFor(Uri url);
}