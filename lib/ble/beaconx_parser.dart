import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../ble/nordic_constants.dart';
import '../ble/nordic_param_helpers.dart';
import '../mk/mk_registry.dart';
import '../models/beaconx_info.dart';

class BeaconXParser {
  BeaconXParser._();

  static final Map<String, BeaconXInfo> _cache = {};
  static final Map<String, DateTime> _lastScanTime = {};
  static final Map<String, DateTime> _lastProcessedScanTime = {};

  static BeaconXInfo? parse(ScanResult result) {
    final record = result.advertisementData;
    final deviceId = result.device.remoteId.str;
    // onScanResults re-emits the full device list; only refresh interval when
    // this device actually advertised again (timestamp changed).
    if (_lastProcessedScanTime[deviceId] == result.timeStamp &&
        _cache.containsKey(deviceId)) {
      return _cache[deviceId];
    }
    final name = record.advName.isNotEmpty ? record.advName : "N/A";
    // MK Sensor (M1P) tags may advertise service AA00.
    final advertisesMk = record.serviceUuids
            .any((u) => u.str128.toLowerCase().startsWith('0000aa00')) ||
        record.serviceData.keys
            .any((u) => u.str128.toLowerCase().startsWith('0000aa00'));
    if (advertisesMk) MkRegistry.add(deviceId);

    var battery = -1;
    var lockState = -1;
    var ambientLightState = -1;
    var tamperState = -1;
    var needParseData = -1;
    var isOta = false;
    List<int>? values;
    var type = -1;
    String? macFromFeab;
    String? advFirmwareVersionHex;
    // if (!mac.contains("94:79")) {
    //   return null;
    // }
    final manufacturer = record.manufacturerData;
    if (manufacturer.containsKey(0x004C)) {
      final bytes = manufacturer[0x004C]!;
      if (bytes.length == 23) {
        type = BeaconXFrameTypes.ibeaconApple;
        values = bytes;
      }
    }

    for (final entry in record.serviceData.entries) {
      final uuid = entry.key.toString().toLowerCase();
      final bytes = entry.value;
      if (uuid.startsWith('feaa')) {
        final frameType = bytes.isNotEmpty ? bytes[0] & 0xFF : -1;
        switch (frameType) {
          case BeaconXFrameTypes.uid:
            if (bytes.length != 20) return null;
            type = frameType;
          case BeaconXFrameTypes.url:
            if (bytes.length < 4 || bytes.length > 20) return null;
            type = frameType;
          case BeaconXFrameTypes.tlm:
            if (bytes.length != 14) return null;
            type = frameType;
          default:
            return null;
        }
        values = bytes;
      } else if (uuid.startsWith('feab')) {
        final frameType = bytes.isNotEmpty ? bytes[0] & 0xFF : -1;
        if (frameType == BeaconXFrameTypes.info) {
          final infoMeta = parseFeabInfoMeta(bytes);
          macFromFeab ??= infoMeta?.mac;
          if (infoMeta?.firmwareVersionHex != null) {
            advFirmwareVersionHex = infoMeta!.firmwareVersionHex;
          }
        } else {
          macFromFeab ??= macFromFeabServiceData(bytes);
        }
        switch (frameType) {
          case BeaconXFrameTypes.info:
            if (bytes.length != 15) return null;
            type = frameType;
            battery = bytesToInt(bytes.sublist(3, 5));
            lockState = bytes[5] & 2;
            final ambientLightSupport = bytes[5] & 4;
            if (ambientLightSupport == 4) {
              ambientLightState = bytes[6] & 2;
            }
            final tamperSupport = bytes[5] & 16;
            if (tamperSupport == 16) {
              tamperState = bytes[6] & 8;
            }
          case BeaconXFrameTypes.ibeacon:
            if (bytes.length != 23) return null;
            type = frameType;
          case BeaconXFrameTypes.axis:
            if (bytes.length != 12 && bytes.length != 21) return null;
            needParseData = bytes.length == 12 ? 0 : 1;
            if (bytes.length == 21) {
              battery = bytesToInt(bytes.sublist(12, 14));
            }
            type = frameType;
          case BeaconXFrameTypes.th:
            if (bytes.length != 7 && bytes.length != 16) return null;
            if (bytes.length == 16) {
              battery = bytesToInt(bytes.sublist(7, 9));
            }
            type = frameType;
          default:
            return null;
        }
        values = bytes;
      } else if (uuid.startsWith('feac')) {
        final frameType = bytes.isNotEmpty ? bytes[0] & 0xFF : -1;
        if (frameType == BeaconXFrameTypes.info) {
          if (bytes.length != 15) return null;
          type = frameType;
          battery = bytesToInt(bytes.sublist(3, 5));
          lockState = bytes[5] & 0xFF;
          values = bytes;
        }
      } else if (uuid.startsWith('eb01')) {
        type = BeaconXFrameTypes.ibeacon;
        if (bytes.length == 8) {
          battery = bytesToInt(bytes.sublist(0, 2));
        }
        if (manufacturer.isEmpty) return null;
        final manufacturerHex = hexString(manufacturer.values.first);
        if (!manufacturerHex.startsWith('0215')) return null;
        final iBeaconHex =
            '50${manufacturerHex.substring(manufacturerHex.length - 2)}0A${manufacturerHex.substring(4, manufacturerHex.length - 2)}';
        values = hexToBytes(iBeaconHex);
      }
    }

    for (final uuid in record.serviceUuids) {
      if (uuid.toString().toLowerCase().startsWith('eaff') && name == 'MK_OTA') {
        isOta = true;
        type = BeaconXFrameTypes.ota;
        values = hexToBytes(uuid.toString().replaceAll('-', ''));
      }
    }

    if (values == null || type == -1) {
      return null;
    }

    final mac = macFromFeab ?? deviceId;

    final previous = _cache[deviceId];
    final previousScanTime = _lastScanTime[deviceId];
    final scanIntervalMs = previousScanTime == null
        ? 0
        : result.timeStamp.difference(previousScanTime).inMilliseconds;
    _lastScanTime[deviceId] = result.timeStamp;
    _lastProcessedScanTime[deviceId] = result.timeStamp;

    final dataHex = hexString(values);
    final validData = <String, BeaconXValidData>{};
    final validEntry = BeaconXValidData(
      type: type,
      dataHex: dataHex,
      txPower: record.txPowerLevel,
    );

    if (type == BeaconXFrameTypes.tlm ||
        type == BeaconXFrameTypes.th ||
        type == BeaconXFrameTypes.axis) {
      validData['$type'] = validEntry;
    } else {
      validData[dataHex] = validEntry;
    }

    final info = (previous ??
            BeaconXInfo(
              mac: mac,
              deviceId: deviceId,
              name: name,
              rssi: result.rssi,
            ))
        .copyWith(
      name: name.isNotEmpty ? name : previous?.name ?? mac,
      rssi: result.rssi,
      batteryMv: battery >= 0 ? battery : previous?.batteryMv ?? -1,
      lockState: lockState >= 0 ? lockState : previous?.lockState ?? -1,
      ambientLightState: ambientLightState >= 0 ? ambientLightState : previous?.ambientLightState ?? -1,
      tamperState: tamperState,
      isOta: isOta,
      connectable: record.connectable,
      txPower: type == BeaconXFrameTypes.info ? record.txPowerLevel : previous?.txPower,
      rangingData: type == BeaconXFrameTypes.info && dataHex.length >= 4
          ? int.parse(dataHex.substring(2, 4), radix: 16)
          : previous?.rangingData,
      needParseData: needParseData >= 0 ? needParseData : previous?.needParseData ?? -1,
      scanIntervalMs: scanIntervalMs,
      advFirmwareVersionHex: advFirmwareVersionHex ?? previous?.advFirmwareVersionHex ?? '',
      validData: {...previous?.validData ?? {}, ...validData},
    );

    _cache[deviceId] = info;
    return info;
  }

  static void clearCache() {
    _cache.clear();
    _lastScanTime.clear();
    _lastProcessedScanTime.clear();
  }
}
