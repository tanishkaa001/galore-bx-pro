import '../ble/nordic_option_lists.dart';
import '../ble/nordic_params_key.dart';

class SlotData {
  SlotData({
    required this.slot,
    required this.frameType,
    this.namespace = '',
    this.instanceId = '',
    this.urlSchemeCode = 0,
    this.urlContent = '',
    this.deviceName = '',
    this.iBeaconUuid = '',
    this.major = '',
    this.minor = '',
    this.advInterval = 1000,
    this.txPower = 0,
    this.rssi0m = 0,
    this.rssi1m = -59,
    this.triggerType = NordicTriggerType.none,
    this.triggerDataHex = '',
  });

  final NordicSlot slot;
  SlotFrameType frameType;
  String namespace;
  String instanceId;
  int urlSchemeCode;
  String urlContent;
  String deviceName;
  String iBeaconUuid;
  String major;
  String minor;
  int advInterval;
  int txPower;
  int rssi0m;
  int rssi1m;
  NordicTriggerType triggerType;
  String triggerDataHex;

  bool get isIBeacon => frameType == SlotFrameType.ibeacon;

  int get advIntervalDisplay => advInterval ~/ 100;

  SlotData copyWith({SlotFrameType? frameType}) {
    return SlotData(
      slot: slot,
      frameType: frameType ?? this.frameType,
      namespace: namespace,
      instanceId: instanceId,
      urlSchemeCode: urlSchemeCode,
      urlContent: urlContent,
      deviceName: deviceName,
      iBeaconUuid: iBeaconUuid,
      major: major,
      minor: minor,
      advInterval: advInterval,
      txPower: txPower,
      rssi0m: rssi0m,
      rssi1m: rssi1m,
      triggerType: triggerType,
      triggerDataHex: triggerDataHex,
    );
  }
}

class ThStoreRecord {
  const ThStoreRecord({
    required this.time,
    required this.temperature,
    required this.humidity,
  });

  final String time;
  final String temperature;
  final String humidity;

  String get line => '$time T$temperature H$humidity';
}

class LightSensorRecord {
  const LightSensorRecord({
    required this.time,
    required this.detected,
  });

  final String time;
  final bool detected;
}

class AxisLiveData {
  const AxisLiveData({
    required this.x,
    required this.y,
    required this.z,
  });

  final String x;
  final String y;
  final String z;
}
