import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/beaconx_info.dart';
import 'nordic_ble_client.dart';
import 'nordic_constants.dart';
import 'nordic_param_helpers.dart';
import 'nordic_params_key.dart';

class NordicDeviceInfo {
  const NordicDeviceInfo({
    this.manufacturer = '',
    this.model = '',
    this.productDate = '',
    this.hardwareVersion = '',
    this.firmwareVersion = '',
    this.softwareVersion = '',
    this.batteryMv = 0,
    this.mac = '',
    this.connectable = false,
    this.deviceType = 0,
    this.slotTypes = const [],
    this.lockStateHex = '',
  });

  final String manufacturer;
  final String model;
  final String productDate;
  final String hardwareVersion;
  final String firmwareVersion;
  final String softwareVersion;
  final int batteryMv;
  final String mac;
  final bool connectable;
  final int deviceType;
  final List<SlotFrameType?> slotTypes;
  final String lockStateHex;

  bool get passwordVerificationEnabled {
    if (lockStateHex.isEmpty) return false;
    final v = int.tryParse(lockStateHex, radix: 16);
    return v == 1;
  }

  bool get isUpgradeDisconnected {
    return firmwareVersion.contains('BXP-DH01') ||
        firmwareVersion.contains('BXP-DH_W7') ||
        firmwareVersion.contains('BXP-D04');
  }

  bool get supportTamperDetect => isUpgradeDisconnected;

  bool get noSingleTrigger => firmwareVersion.contains('BXP-C');

  NordicDeviceInfo copyWith({
    String? manufacturer,
    String? model,
    String? productDate,
    String? hardwareVersion,
    String? firmwareVersion,
    String? softwareVersion,
    int? batteryMv,
    String? mac,
    bool? connectable,
    int? deviceType,
    List<SlotFrameType?>? slotTypes,
    String? lockStateHex,
  }) {
    return NordicDeviceInfo(
      manufacturer: manufacturer ?? this.manufacturer,
      model: model ?? this.model,
      productDate: productDate ?? this.productDate,
      hardwareVersion: hardwareVersion ?? this.hardwareVersion,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      softwareVersion: softwareVersion ?? this.softwareVersion,
      batteryMv: batteryMv ?? this.batteryMv,
      mac: mac ?? this.mac,
      connectable: connectable ?? this.connectable,
      deviceType: deviceType ?? this.deviceType,
      slotTypes: slotTypes ?? this.slotTypes,
      lockStateHex: lockStateHex ?? this.lockStateHex,
    );
  }
}

class NordicDeviceSession {
  NordicDeviceSession._({
    required this.beaconInfo,
    required this.client,
    required this.deviceInfo,
    this.password = '',
  });

  final BeaconXInfo beaconInfo;
  final NordicBleClient client;
  NordicDeviceInfo deviceInfo;
  final String password;

  var _slotTabLoaded = false;
  var _settingTabLoaded = false;
  var _deviceTabLoaded = false;

  bool get isSlotTabLoaded => _slotTabLoaded;
  bool get isSettingTabLoaded => _settingTabLoaded;
  bool get isDeviceTabLoaded => _deviceTabLoaded;

  static NordicDeviceSession? _active;

  static NordicDeviceSession? get active => _active;

  static Future<NordicDeviceSession> connect({
    required BeaconXInfo beaconInfo,
    String? password,
  }) async {
    final isOta = beaconInfo.isOta;
    final bluetoothDevice = BluetoothDevice.fromId(beaconInfo.deviceId);
    final client = NordicBleClient();
    debugPrint(
      '[BXP-Nordic] connecting to ${beaconInfo.mac} (id=${beaconInfo.deviceId}, ota=$isOta, hasPassword=${password != null && password.isNotEmpty})',
    );
    await client.connectWithRetry(bluetoothDevice, isOta: isOta);

    if (!isOta) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final hasPassword = password != null && password.isNotEmpty;
      if (!hasPassword) {
        final lockState = await client.readLockStateHex();
        if (lockState == '00') {
          debugPrint('[BXP-Nordic] device locked, disconnecting for password input');
          await client.disconnect();
          throw const NordicPasswordRequiredException();
        }
        debugPrint('[BXP-Nordic] lock_state=$lockState, no unlock needed');
      } else {
        final lockState = await client.unlockWithPassword(password);
        debugPrint('[BXP-Nordic] read lock_state after unlock: $lockState');
        if (lockState == '00') {
          debugPrint('[BXP-Nordic] unlock failed, password incorrect');
          await client.disconnect();
          throw NordicProtocolException('Password incorrect');
        }
        debugPrint('[BXP-Nordic] unlock success');
      }
    }

    final session = NordicDeviceSession._(
      beaconInfo: beaconInfo,
      client: client,
      deviceInfo: NordicDeviceInfo(
        mac: formatMacAddress(beaconInfo.mac.replaceAll(':', '')),
        connectable: beaconInfo.connectable,
        batteryMv: beaconInfo.batteryMv > 0 ? beaconInfo.batteryMv : 0,
      ),
      password: password ?? '',
    );
    _active = session;
    debugPrint('[BXP-Nordic] connect complete, navigating to detail');
    return session;
  }

  /// SLOT tab: DeviceType + SlotType (native shows SLOT first).
  Future<void> loadSlotTabData() async {
    if (_slotTabLoaded) {
      return;
    }
    debugPrint('[BXP-Nordic] loading slot tab data...');
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final deviceType = await client.readDeviceType();
    final slotTypeBytes = await client.readSlotTypes();
    var slotTypes = SlotFrameType.parseList(slotTypeBytes);
    // Per native: need switch channel (A3C87502) then read slot data (A3C8750A).
    // Use slot data's first byte (frame type code) as the source of truth when available.
    try {
      final fromData = <SlotFrameType?>[];
      for (var i = 0; i < 6; i++) {
        final slot = NordicSlot.values[i];
        await client.selectSlot(slot);
        final slotDataBytes = await client.readCharacteristicRaw(NordicUuids.advSlotData);
        final code = slotDataBytes.isEmpty ? null : (slotDataBytes[0] & 0xFF);
        fromData.add(code == null ? null : SlotFrameType.fromCode(code));
      }
      if (fromData.any((t) => t != null)) {
        slotTypes = fromData;
      }
    } catch (e) {
      debugPrint('[BXP-Nordic] read slot data types failed: $e');
    }
    final versionInfo = await _readSlotVersionInfo(client);
    debugPrint(
      '[BXP-Nordic] slot types: ${slotTypes.map((t) => t?.label ?? '?').join(', ')}',
    );
    debugPrint(
      '[BXP-Nordic] productDate=${versionInfo.productDate}, firmware=${versionInfo.firmwareVersion}',
    );

    deviceInfo = deviceInfo.copyWith(
      deviceType: deviceType,
      slotTypes: slotTypes,
      productDate: versionInfo.productDate,
      firmwareVersion: versionInfo.firmwareVersion,
    );
    _slotTabLoaded = true;
    debugPrint('[BXP-Nordic] slot tab data loaded');
  }

  /// SETTING tab: Connectable + lock state + device type (if needed).
  Future<void> loadSettingTabData() async {
    if (_settingTabLoaded) {
      return;
    }
    debugPrint('[BXP-Nordic] loading setting tab data...');

    var deviceType = deviceInfo.deviceType;
    if (!_slotTabLoaded) {
      deviceType = await client.readDeviceType();
    }

    final connectableBytes = await client.readCharacteristicRaw(NordicUuids.connectable);
    final connectable = connectableBytes.isNotEmpty && connectableBytes[0] == 1;
    final lockStateHex = await client.readLockStateHex();

    deviceInfo = deviceInfo.copyWith(
      deviceType: deviceType,
      connectable: connectable,
      lockStateHex: lockStateHex,
    );
    _settingTabLoaded = true;
    debugPrint('[BXP-Nordic] setting tab data loaded');
  }

  /// DEVICE tab: MAC, manufacturer info, battery, etc.
  Future<void> loadDeviceTabData() async {
    if (_deviceTabLoaded) {
      return;
    }
    debugPrint('[BXP-Nordic] loading device tab data...');

    final macResponse = await client.readParam(NordicParamsKey.getDeviceMac);
    final macHex = hexString(macResponse.data);
    final macRaw = macHex.length >= 12 ? macHex.substring(macHex.length - 12) : macHex;
    final mac = formatMacAddress(macRaw);

    final infoFields = await _readDeviceInfoFields(client);
    final batteryMv = await client.readBatteryMv();

    var deviceType = deviceInfo.deviceType;
    var connectable = deviceInfo.connectable;
    if (!_slotTabLoaded && !_settingTabLoaded) {
      deviceType = await client.readDeviceType();
      final connectableBytes = await client.readCharacteristicRaw(NordicUuids.connectable);
      connectable = connectableBytes.isNotEmpty && connectableBytes[0] == 1;
    }

    deviceInfo = deviceInfo.copyWith(
      manufacturer: infoFields.manufacturer,
      model: infoFields.model,
      productDate: deviceInfo.productDate.isNotEmpty
          ? deviceInfo.productDate
          : infoFields.productDate,
      hardwareVersion: infoFields.hardwareVersion,
      firmwareVersion: deviceInfo.firmwareVersion.isNotEmpty
          ? deviceInfo.firmwareVersion
          : infoFields.firmwareVersion,
      softwareVersion: infoFields.softwareVersion,
      batteryMv: batteryMv,
      mac: mac,
      deviceType: deviceType,
      connectable: connectable,
    );
    _deviceTabLoaded = true;
    debugPrint('[BXP-Nordic] device tab data loaded');
  }

  static Future<({
    String productDate,
    String firmwareVersion,
  })> _readSlotVersionInfo(NordicBleClient client) async {
    var productDate = '';
    var firmwareVersion = '';

    if (client.hasCharacteristic(NordicUuids.serialNumber)) {
      productDate = (await client.readDeviceInfoString(NordicUuids.serialNumber)).trim();
      client.applyProductDateForNewVersion(productDate);
    }
    if (client.hasCharacteristic(NordicUuids.firmwareRevision)) {
      firmwareVersion =
          (await client.readDeviceInfoString(NordicUuids.firmwareRevision)).trim();
    }

    if (client.isNewVersion) {
      if (productDate.isEmpty) {
        final dateData = (await client.readParam(NordicParamsKey.getNewProductDate)).data;
        productDate = _formatNewProductDate(dateData);
        if (dateData.length >= 2) {
          final year = (dateData[0] << 8) | dateData[1];
          client.applyNewVersionFromYear(year);
        }
      }
      if (firmwareVersion.isEmpty) {
        firmwareVersion = bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewFirmwareVersion)).data,
        ).trim();
      }
    }

    return (productDate: productDate, firmwareVersion: firmwareVersion);
  }

  static String _formatNewProductDate(List<int> data) {
    if (data.length < 4) {
      return bytesToAscii(data);
    }
    final year = (data[0] << 8) | data[1];
    final month = (data[2] & 0xFF).toString().padLeft(2, '0');
    final day = (data[3] & 0xFF).toString().padLeft(2, '0');
    return '$year/$month/$day';
  }

  static Future<({
    String manufacturer,
    String model,
    String productDate,
    String hardwareVersion,
    String firmwareVersion,
    String softwareVersion,
  })> _readDeviceInfoFields(NordicBleClient client) async {
    final isNew = client.isNewVersion;
    debugPrint('[BXP-Nordic] read device info fields isNewVersion=$isNew');

    if (isNew) {
      return (
        manufacturer: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewManufacturerName)).data,
        ),
        model: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewProductMode)).data,
        ),
        productDate: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewProductDate)).data,
        ),
        hardwareVersion: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewHardwareVersion)).data,
        ),
        firmwareVersion: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewFirmwareVersion)).data,
        ),
        softwareVersion: bytesToAscii(
          (await client.readParam(NordicParamsKey.getNewSoftwareVersion)).data,
        ),
      );
    }

    return (
      manufacturer: await client.readDeviceInfoString(NordicUuids.manufacturerName),
      model: await client.readDeviceInfoString(NordicUuids.modelNumber),
      productDate: await client.readDeviceInfoString(NordicUuids.serialNumber),
      hardwareVersion: await client.readDeviceInfoString(NordicUuids.hardwareRevision),
      firmwareVersion: await client.readDeviceInfoString(NordicUuids.firmwareRevision),
      softwareVersion: await client.readDeviceInfoString(NordicUuids.softwareRevision),
    );
  }

  Future<void> disconnect() async {
    await client.disconnect();
    clearActiveIfMatches(this);
  }

  static void clearActiveIfMatches(NordicDeviceSession session) {
    if (_active == session) {
      _active = null;
    }
  }
}
