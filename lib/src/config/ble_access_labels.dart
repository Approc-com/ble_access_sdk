import '../models/gateway_presence.dart';

class BleAccessLabels {
  const BleAccessLabels({
    this.gatewayName = 'Gateway',
    this.actionLabel = 'Open',
    this.actionBusyLabel = 'Sending request…',
    this.searchingLabel = 'searching…',
    this.connectingLabel = 'connecting…',
    this.onlineLabel = 'online',
    this.inUseLabel = 'in use',
  });

  final String gatewayName;
  final String actionLabel;
  final String actionBusyLabel;
  final String searchingLabel;
  final String connectingLabel;
  final String onlineLabel;
  final String inUseLabel;

  String chipLabel(GatewayPresence presence) => switch (presence) {
        GatewayPresence.connecting => '$gatewayName $connectingLabel',
        GatewayPresence.inUse => '$gatewayName $inUseLabel',
        GatewayPresence.online => '$gatewayName $onlineLabel',
        GatewayPresence.searching => '$gatewayName $searchingLabel',
      };
}
