import 'gateway_identity.dart';

enum ActivationResultType {
  activated,
  alreadyActivated,
  failed,
  notFound,
  connectionFailed,
  secretInvalid,
  permissionDenied,
}

class ActivationResult {
  const ActivationResult({
    required this.type,
    this.message = '',
    this.identity,
  });

  final ActivationResultType type;
  final String message;
  final GatewayIdentity? identity;

  bool get isActivated =>
      type == ActivationResultType.activated ||
      type == ActivationResultType.alreadyActivated;

  bool get isFreshActivation => type == ActivationResultType.activated;
}
