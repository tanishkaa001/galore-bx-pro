class BeaconXInfo {
  BeaconXInfo({
    required this.mac,
    required this.deviceId,
    required this.name,
    required this.rssi,
    this.batteryMv = -1,
    this.lockState = -1,
    this.ambientLightState = -1,
    this.tamperState = -1,
    this.isOta = false,
    this.connectable = false,
    this.txPower,
    this.rangingData,
    this.needParseData = -1,
    this.scanIntervalMs = 0,
    this.advFirmwareVersionHex = '',
    this.validData = const {},
  });

  final String mac;
  /// Platform BLE identifier (`remoteId`); used for connect on iOS.
  final String deviceId;
  String name;
  int rssi;
  int batteryMv;
  int lockState;
  int ambientLightState;
  int tamperState;
  bool isOta;
  bool connectable;
  int? txPower;
  int? rangingData;
  int needParseData;
  int scanIntervalMs;
  /// FEAB INFO (0x40) tail: 2-byte firmware version from advertisement.
  String advFirmwareVersionHex;
  final Map<String, BeaconXValidData> validData;

  bool get passwordLocked => lockState == 0;

  List<BeaconXValidData> get sortedValidData {
    final list = validData.values.toList()..sort((a, b) => a.type.compareTo(b.type));
    return list;
  }

  bool get hasInfoFrame =>
      validData.values.any((entry) => entry.type == BeaconXValidDataTypes.info);

  BeaconXInfo copyWith({
    String? name,
    int? rssi,
    int? batteryMv,
    int? lockState,
    int? ambientLightState,
    int? tamperState,
    bool? isOta,
    bool? connectable,
    int? txPower,
    int? rangingData,
    int? needParseData,
    int? scanIntervalMs,
    String? advFirmwareVersionHex,
    Map<String, BeaconXValidData>? validData,
  }) {
    return BeaconXInfo(
      mac: mac,
      deviceId: deviceId,
      name: name ?? this.name,
      rssi: rssi ?? this.rssi,
      batteryMv: batteryMv ?? this.batteryMv,
      lockState: lockState ?? this.lockState,
      ambientLightState: ambientLightState ?? this.ambientLightState,
      tamperState: tamperState ?? this.tamperState,
      isOta: isOta ?? this.isOta,
      connectable: connectable ?? this.connectable,
      txPower: txPower ?? this.txPower,
      rangingData: rangingData ?? this.rangingData,
      needParseData: needParseData ?? this.needParseData,
      scanIntervalMs: scanIntervalMs ?? this.scanIntervalMs,
      advFirmwareVersionHex: advFirmwareVersionHex ?? this.advFirmwareVersionHex,
      validData: validData ?? this.validData,
    );
  }
}

class BeaconXValidData {
  const BeaconXValidData({
    required this.type,
    required this.dataHex,
    this.txPower,
  });

  final int type;
  final String dataHex;
  final int? txPower;
}

class BeaconXValidDataTypes {
  BeaconXValidDataTypes._();

  static const uid = 0x00;
  static const url = 0x10;
  static const tlm = 0x20;
  static const ibeaconApple = 0x02;
  static const info = 0x40;
  static const ibeacon = 0x50;
  static const axis = 0x60;
  static const th = 0x70;
  static const ota = 0x100;
}
