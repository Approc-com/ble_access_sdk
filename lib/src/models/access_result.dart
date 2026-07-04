enum AccessResultType {
  success,
  gatewayBusy,
  denied,
  notFound,
  connectionFailed,
  permissionDenied,
  cooldown,
  invalidCredential,
  error,
}

class AccessResult {
  const AccessResult({required this.type, required this.message});

  final AccessResultType type;
  final String message;

  bool get isSuccess => type == AccessResultType.success;
}
