import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'ble_log.dart';
import 'nordic_constants.dart';
import 'nordic_crypto.dart';
import 'nordic_disconnect_event.dart';
import 'nordic_param_helpers.dart';
import 'nordic_params_key.dart';
import 'nordic_protocol_codec.dart';
import 'nordic_slot_codec.dart';
import '../models/slot_data.dart';

enum NordicOrderType { read, write, writeNoResponse }

class NordicBleClient {
  final Map<String, BluetoothCharacteristic> _characteristics = {};
  final Map<String, StreamSubscription<List<int>>> _notifySubscriptions = {};
  final _disconnectController = StreamController<NordicDisconnectEvent>.broadcast();
  final _lockTimeoutController = StreamController<NordicLockTimeoutEvent>.broadcast();
  final _thNotifyController = StreamController<List<int>>.broadcast();
  final _storeNotifyController = StreamController<List<int>>.broadcast();
  final _axisNotifyController = StreamController<List<int>>.broadcast();
  final _lightNotifyController = StreamController<List<int>>.broadcast();
  final _lightCurrentController = StreamController<List<int>>.broadcast();
  StreamSubscription<BluetoothConnectionState>? _connectionStateSubscription;
  Future<void> _requestChain = Future<void>.value();
  Completer<List<int>>? _pendingParamCompleter;
  int? _pendingParamKey;

  BluetoothDevice? _device;
  bool _isOtaMode = false;

  Stream<NordicDisconnectEvent> get disconnectEvents => _disconnectController.stream;
  Stream<NordicLockTimeoutEvent> get lockTimeoutEvents => _lockTimeoutController.stream;
  Stream<List<int>> get thNotifyEvents => _thNotifyController.stream;
  Stream<List<int>> get storeNotifyEvents => _storeNotifyController.stream;
  Stream<List<int>> get axisNotifyEvents => _axisNotifyController.stream;
  Stream<List<int>> get lightNotifyEvents => _lightNotifyController.stream;
  Stream<List<int>> get lightCurrentEvents => _lightCurrentController.stream;

  BluetoothDevice? get device => _device;
  bool get isConnected => _device?.isConnected ?? false;
  bool get isOtaMode => _isOtaMode;
  bool get isNewVersion =>
      _isNewVersionOverride ?? (_characteristics[NordicUuids.modelNumber] == null);

  bool hasCharacteristic(String uuid) => _characteristics.containsKey(uuid);

  /// Native updates [MokoSupport.isNewVersion] from product date year (2A25).
  void applyProductDateForNewVersion(String productDate) {
    if (productDate.length < 4) {
      return;
    }
    final year = int.tryParse(productDate.substring(0, 4));
    if (year != null) {
      _isNewVersionOverride = year >= 2021;
    }
  }

  void applyNewVersionFromYear(int year) {
    _isNewVersionOverride = year >= 2021;
  }

  bool? _isNewVersionOverride;

  Future<void> connectWithRetry(BluetoothDevice device, {bool isOta = false}) async {
    _device = device;
    _isOtaMode = isOta;
    final deadline = DateTime.now().add(NordicProtocolConstants.connectTotalTimeout);
    Object? lastError;

    for (var attempt = 0; attempt < NordicProtocolConstants.connectMaxAttempts; attempt++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException(
          'Connection timed out after ${NordicProtocolConstants.connectTotalTimeout.inSeconds}s',
        );
      }

      try {
        if (device.isConnected) {
          await device.disconnect();
        }
        await device.connect(timeout: remaining, autoConnect: false);
        if (Platform.isAndroid) {
          await device.requestMtu(247);
          try {
            await device.requestConnectionPriority(
              connectionPriorityRequest: ConnectionPriority.high,
            );
          } catch (_) {
            // Not supported on this phone; the link still works.
          }
        }
        await _discoverServices(device);
        if (!_isOtaMode) {
          await _enableCoreNotifications();
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        _listenConnectionState(device);
        return;
      } on MkSensorDetectedException {
        rethrow;
      } catch (error) {
        lastError = error;
        debugPrint('[BXP-Nordic] connect attempt ${attempt + 1} failed: $error');
        if (attempt < NordicProtocolConstants.connectMaxAttempts - 1) {
          await Future<void>.delayed(
            const Duration(milliseconds: NordicProtocolConstants.connectRetryDelayMs),
          );
        }
      }
    }

    throw lastError ?? Exception('Connection failed');
  }

  Future<void> disconnect() async {
    _mkReady = false;
    await _clearSubscriptions();
    final device = _device;
    _device = null;
    _characteristics.clear();
    if (device != null && device.isConnected) {
      await device.disconnect();
    }
  }

  Future<String> readLockStateHex() async {
    final value = await _readCharacteristic(NordicUuids.lockState);
    final hex = hexString(value);
    debugPrint('[BXP-Nordic] read lock_state: $hex (raw: $value)');
    return hex;
  }

  Future<int> readLockState() async {
    final value = await _readCharacteristic(NordicUuids.lockState);
    final state = value.isEmpty ? 0 : value[0] & 0xFF;
    debugPrint('[BXP-Nordic] read lock_state: $state (raw: $value)');
    return state;
  }

  Future<void> setPasswordVerification(bool enabled) async {
    await _writeCharacteristic(NordicUuids.lockState, [enabled ? 1 : 2]);
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final oldBytes = passwordToBytes(oldPassword);
    final newBytes = passwordToBytes(newPassword);
    final encrypted = nordicAesEncrypt(newBytes, oldBytes);
    await _writeCharacteristic(NordicUuids.lockState, [0x00, ...encrypted]);
  }

  Future<List<int>> readUnlockChallenge() async {
    final value = await _readCharacteristic(NordicUuids.unlock);
    debugPrint('[BXP-Nordic] read unlock challenge: ${hexString(value)} (raw: $value)');
    return value;
  }

  Future<void> writeUnlock(List<int> encrypted) async {
    debugPrint('[BXP-Nordic] write unlock data: ${hexString(encrypted)} (raw: $encrypted)');
    await _writeCharacteristic(NordicUuids.unlock, encrypted);
  }

  /// Unlock after reconnect: read challenge -> AES encrypt -> write unlock -> verify lock_state.
  Future<String> unlockWithPassword(String password) async {
    final challenge = await readUnlockChallenge();
    final passwordBytes = passwordToBytes(password);
    debugPrint('[BXP-Nordic] unlock password bytes: ${hexString(passwordBytes)}');
    final encrypted = nordicAesEncrypt(challenge, passwordBytes);
    await writeUnlock(encrypted);
    return readLockStateHex();
  }

  Future<NordicParamResponse> readParam(NordicParamsKey key) async {
    final response = await _sendParamsFrame(
      NordicProtocolCodec.buildReadFrame(key),
      key.code,
    );
    final parsed = NordicProtocolCodec.parseResponse(response);
    if (parsed == null) {
      throw NordicProtocolException('Invalid read response for 0x${key.code.toRadixString(16)}');
    }
    return parsed;
  }

  Future<bool> writeParam({
    required NordicParamsKey key,
    required List<int> data,
  }) async {
    final response = await _sendParamsFrame(
      NordicProtocolCodec.buildWriteFrame(key: key, data: data),
      key.code,
    );
    return NordicProtocolCodec.isWriteSuccess(response, key.code);
  }

  Future<List<int>> readCharacteristicRaw(String uuid) => _readCharacteristic(uuid);

  Future<void> writeCharacteristicRaw(String uuid, List<int> data) =>
      _writeCharacteristic(uuid, data);

  Future<String> readDeviceInfoString(String uuid) async {
    final value = await _readCharacteristic(uuid);
    return bytesToAscii(value);
  }

  Future<List<int>> readSlotTypes() async {
    final value = await _readCharacteristic(NordicUuids.slotType);
    debugPrint('[BXP-Nordic] read slot_type (${NordicUuids.slotType}): ${hexString(value)}');
    return value;
  }

  Future<int> readDeviceType() async {
    final value = await _readCharacteristic(NordicUuids.deviceType);
    final type = value.isEmpty ? 0 : (value.length == 1 ? value[0] : value[1]) & 0xFF;
    debugPrint('[BXP-Nordic] read device_type: $type (raw: $value)');
    return type;
  }

  Future<int> readBatteryMv() async {
    final value = await _readCharacteristic(NordicUuids.battery);
    final mv = bytesToInt(value);
    debugPrint('[BXP-Nordic] read battery: ${mv}mV (raw: $value)');
    return mv;
  }

  Future<void> selectSlot(NordicSlot slot) async {
    await _writeCharacteristic(NordicUuids.advSlot, [slot.slotNumber]);
  }

  Future<void> factoryReset() async {
    await _writeCharacteristic(NordicUuids.resetDevice, [0x00]);
  }

  Future<void> saveSlotData(SlotData data) async {
    await selectSlot(data.slot);
    await writeCharacteristicRaw(NordicUuids.advSlotData, NordicSlotCodec.buildSlotPayload(data));
    await writeCharacteristicRaw(NordicUuids.radioTxPower, [data.txPower < 0 ? 256 + data.txPower : data.txPower]);
    final rssi = data.isIBeacon ? data.rssi1m : data.rssi0m;
    await writeCharacteristicRaw(NordicUuids.advTxPower, [rssi < 0 ? 256 + rssi : rssi]);
    await writeCharacteristicRaw(
      NordicUuids.advInterval,
      NordicSlotCodec.buildAdvIntervalBytes(data.advIntervalDisplay),
    );
  }

  Future<void> writeTriggerFrame(List<int> frame) async {
    await _writeCharacteristic(NordicUuids.params, frame);
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  Future<void> enableThNotify() => _enableOptionalNotify(NordicUuids.thNotify, _thNotifyController);
  Future<void> disableThNotify() => _disableOptionalNotify(NordicUuids.thNotify);
  Future<void> enableStoreNotify() => _enableOptionalNotify(NordicUuids.storeNotify, _storeNotifyController);
  Future<void> disableStoreNotify() => _disableOptionalNotify(NordicUuids.storeNotify);
  Future<void> enableAxisNotify() => _enableOptionalNotify(NordicUuids.threeAxisNotify, _axisNotifyController);
  Future<void> disableAxisNotify() => _disableOptionalNotify(NordicUuids.threeAxisNotify);
  Future<void> enableLightNotify() => _enableOptionalNotify(NordicUuids.lightSensorNotify, _lightNotifyController);
  Future<void> disableLightNotify() => _disableOptionalNotify(NordicUuids.lightSensorNotify);
  Future<void> enableLightCurrentNotify() => _enableOptionalNotify(NordicUuids.lightSensorCurrent, _lightCurrentController);
  Future<void> disableLightCurrentNotify() => _disableOptionalNotify(NordicUuids.lightSensorCurrent);

  Future<void> _enableOptionalNotify(
    String uuid,
    StreamController<List<int>> controller,
  ) async {
    if (!_characteristics.containsKey(uuid)) return;
    await _subscribe(uuid, controller.add);
  }

  Future<void> _disableOptionalNotify(String uuid) async {
    final characteristic = _characteristics[uuid];
    if (characteristic == null) return;
    await _notifySubscriptions[uuid]?.cancel();
    _notifySubscriptions.remove(uuid);
    await characteristic.setNotifyValue(false);
  }

  Future<void> _discoverServices(BluetoothDevice device) async {
    _characteristics.clear();
    _mkParams = null;
    _mkPassword = null;
    final services = await device.discoverServices();
    debugPrint(
      '[BXP-Nordic] services: ${services.map((s) => s.serviceUuid.str128).join(', ')}',
    );
    final summary = StringBuffer();
    for (final service in services) {
      summary.writeln('Service ${_shortId(service.serviceUuid)}');
      for (final c in service.characteristics) {
        final pr = c.properties;
        final id = _shortId(c.characteristicUuid);
        summary.writeln(
          '  $id${pr.read ? ' R' : ''}${pr.write ? ' W' : ''}${pr.writeWithoutResponse ? ' WnR' : ''}'
          '${pr.notify ? ' N' : ''}${pr.indicate ? ' I' : ''}',
        );
        if (id == 'aa01') _mkParams = c;
        if (id == 'aa04') _mkPassword = c;
      }
    }
    BleLog.services.value = summary.toString();
    debugPrint(
      '[BXP-Nordic] MK Sensor channel (AA01): ${_mkParams != null ? 'found' : 'not found'}',
    );

    final deviceInfo = _findService(services, NordicUuids.deviceInfoService);
    if (deviceInfo != null) {
      _putChar(deviceInfo, NordicUuids.modelNumber);
      _putChar(deviceInfo, NordicUuids.serialNumber);
      _putChar(deviceInfo, NordicUuids.firmwareRevision);
      _putChar(deviceInfo, NordicUuids.hardwareRevision);
      _putChar(deviceInfo, NordicUuids.softwareRevision);
      _putChar(deviceInfo, NordicUuids.manufacturerName);
    }

    final custom = _findService(services, NordicUuids.customService);
    if (custom != null) {
      for (final uuid in [
        NordicUuids.params,
        NordicUuids.lockedNotify,
        NordicUuids.deviceType,
        NordicUuids.slotType,
        NordicUuids.battery,
        NordicUuids.disconnect,
        NordicUuids.threeAxisNotify,
        NordicUuids.thNotify,
        NordicUuids.storeNotify,
        NordicUuids.lightSensorNotify,
        NordicUuids.lightSensorCurrent,
      ]) {
        _putChar(custom, uuid);
      }
    }

    final eddystone = _findService(services, NordicUuids.eddystoneService);
    if (eddystone != null) {
      for (final uuid in [
        NordicUuids.advSlot,
        NordicUuids.advInterval,
        NordicUuids.radioTxPower,
        NordicUuids.advTxPower,
        NordicUuids.lockState,
        NordicUuids.unlock,
        NordicUuids.advSlotData,
        NordicUuids.resetDevice,
        NordicUuids.connectable,
      ]) {
        _putChar(eddystone, uuid);
      }
    }

    final ota = _findService(services, NordicUuids.otaService);
    if (ota != null && custom == null) {
      _isOtaMode = true;
      return;
    }

    if (!_isOtaMode &&
        (_characteristics[NordicUuids.disconnect] == null ||
            _characteristics[NordicUuids.lockedNotify] == null)) {
      if (_mkParams != null) {
        // Not a BeaconX Pro: this is an MK Sensor (M1P) tag.
        await device.disconnect();
        throw const MkSensorDetectedException();
      }
      throw NordicProtocolException('Required characteristics not found');
    }
  }

  Future<void> _enableCoreNotifications() async {
    await _subscribe(NordicUuids.disconnect, _handleDisconnectNotify);
    // E62A0002 (params) is write-only; read/write results arrive on E62A0003.
    await _subscribe(NordicUuids.lockedNotify, _handleLockedNotify);
  }

  void _handleDisconnectNotify(List<int> value) {
    final event = NordicDisconnectEvent.fromNotificationBytes(value);
    if (event != null) {
      _disconnectController.add(event);
    }
  }

  void _handleLockedNotify(List<int> value) {
    if (value.isEmpty) {
      return;
    }
    if (NordicProtocolCodec.isParamFrameHeader(value[0])) {
      final pending = _pendingParamCompleter;
      final expectedKey = _pendingParamKey;
      if (pending != null &&
          expectedKey != null &&
          value.length >= 2 &&
          (value[1] & 0xFF) == expectedKey &&
          !pending.isCompleted) {
        debugPrint('[BXP-Nordic] param response (E62A0003): ${hexString(value)}');
        pending.complete(value);
      }
      return;
    }
    if (value.length >= 2 && (value[1] & 0xFF) == 0x63) {
      debugPrint('[BXP-Nordic] lock timeout notify: ${hexString(value)}');
      _lockTimeoutController.add(const NordicLockTimeoutEvent());
      return;
    }
    debugPrint('[BXP-Nordic] E62A0003 notify (ignored): ${hexString(value)}');
  }

  // ---------------------------------------------------------------------------
  // MK Sensor channel (service AA00). Some MOKO beacons (M1P family) blink and
  // ring through this channel, not through the BeaconX Pro params channel.

  /// '0000aa01-0000-1000-8000-00805f9b34fb' -> 'aa01'; other UUIDs -> first 8 chars.
  static String _shortId(Guid g) {
    final full = g.str128.toLowerCase();
    return full.endsWith('-0000-1000-8000-00805f9b34fb') ? full.substring(4, 8) : full.substring(0, 8);
  }

  BluetoothCharacteristic? _mkParams;
  BluetoothCharacteristic? _mkPassword;
  bool _mkReady = false;

  bool get hasMkSensorChannel => _mkParams != null;

  /// Sends `EA <flag> <key> <len> <data>` and waits for `EB <flag> <key> ...`.
  /// Returns null if the beacon does not answer.
  Future<List<int>?> _mkRequest(BluetoothCharacteristic c, List<int> data) async {
    final done = Completer<List<int>>();
    final sub = c.onValueReceived.listen((v) {
      if (v.length >= 4 && v[0] == 0xEB && v[1] == data[1] && v[2] == data[2] && !done.isCompleted) {
        done.complete(v);
      }
    });
    try {
      debugPrint('[BXP-Nordic] MK write: ${hexString(data)}');
      await c.write(data, withoutResponse: !c.properties.write && c.properties.writeWithoutResponse);
      final reply = await done.future.timeout(const Duration(seconds: 3));
      debugPrint('[BXP-Nordic] MK reply: ${hexString(reply)}');
      return reply;
    } on TimeoutException {
      debugPrint('[BXP-Nordic] MK no reply');
      return null;
    } finally {
      await sub.cancel();
    }
  }

  Future<void> _mkPrepare(String password) async {
    if (_mkReady) return;
    for (final c in [_mkParams, _mkPassword]) {
      if (c == null) continue;
      try {
        await c.setNotifyValue(true);
      } catch (e) {
        debugPrint('[BXP-Nordic] MK notify failed: $e');
      }
    }
    final pw = _mkPassword;
    if (pw != null && password.isNotEmpty) {
      final bytes = password.codeUnits;
      await _mkRequest(pw, [0xEA, 0x01, 0x51, bytes.length, ...bytes]);
    }
    _mkReady = true;
  }

  /// Starts the LED ([led] true) or buzzer on an MK Sensor beacon.
  /// [seconds] 1..600, [intervalSteps] 1..100 (each step = 100 ms).
  Future<bool> mkRemind({
    required bool led,
    required int seconds,
    required int intervalSteps,
    required String password,
  }) {
    return _enqueueRequest(() async {
      final c = _mkParams;
      if (c == null) return false;
      await _mkPrepare(password);
      final interval = intervalSteps * 100;
      final duration = seconds * 10;
      final reply = await _mkRequest(c, [
        0xEA,
        0x01,
        led ? 0x61 : 0x62,
        0x05,
        led ? 0x03 : 0x0E,
        (interval >> 8) & 0xFF,
        interval & 0xFF,
        (duration >> 8) & 0xFF,
        duration & 0xFF,
      ]);
      return reply == null || (reply.length >= 5 && reply[4] == 0xAA);
    });
  }

  /// Writes a params frame with a confirmed write (if the beacon allows it),
  /// without waiting for a reply. Used as a second try for reminders.
  Future<void> writeParamsConfirmed(List<int> frame) {
    return _enqueueRequest(() async {
      final c = _require(NordicUuids.params);
      final withResponse = c.properties.write;
      debugPrint('[BXP-Nordic] write param (${withResponse ? 'confirmed' : 'no response'}): ${hexString(frame)}');
      await c.write(frame, withoutResponse: !withResponse);
    });
  }

  Future<List<int>> _sendParamsFrame(List<int> payload, int key) {
    return _enqueueRequest(() async {
      final device = _device;
      if (device == null) {
        throw NordicProtocolException('Device not connected');
      }

      final expectedKey = key & 0xFF;
      final completer = Completer<List<int>>();
      final lockedNotifyUuid = Guid(NordicUuids.lockedNotify).str128;

      void tryComplete(List<int> value) {
        if (value.length < 2 ||
            !NordicProtocolCodec.isParamFrameHeader(value[0]) ||
            (value[1] & 0xFF) != expectedKey ||
            completer.isCompleted) {
          return;
        }
        debugPrint('[BXP-Nordic] param response (E62A0003): ${hexString(value)}');
        completer.complete(value);
      }

      // Use the global FBP event stream; per-characteristic onValueReceived can
      // miss notifications when primaryServiceUuid / instanceId filters differ.
      late final StreamSubscription<OnCharacteristicReceivedEvent> subscription;
      subscription = FlutterBluePlus.events.onCharacteristicReceived
          .where((event) => event.device.remoteId == device.remoteId)
          .where((event) => event.error == null)
          .where((event) => event.characteristic.characteristicUuid.str128 == lockedNotifyUuid)
          .listen((event) => tryComplete(event.value));

      _pendingParamKey = expectedKey;
      _pendingParamCompleter = completer;
      try {
        await _writeCharacteristicDirect(NordicUuids.params, payload);

        final notifyChar = _require(NordicUuids.lockedNotify);
        for (var attempt = 0; attempt < 20 && !completer.isCompleted; attempt++) {
          tryComplete(notifyChar.lastValue);
          if (completer.isCompleted) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }

        return await completer.future.timeout(
          NordicProtocolConstants.requestTimeout,
          onTimeout: () => throw NordicProtocolTimeoutException(expectedKey.toRadixString(16)),
        );
      } finally {
        _pendingParamCompleter = null;
        _pendingParamKey = null;
        await subscription.cancel();
      }
    });
  }

  Future<List<int>> _readCharacteristic(String uuid) {
    return _enqueueRequest(() => _readCharacteristicDirect(uuid));
  }

  Future<List<int>> _readCharacteristicDirect(String uuid) async {
    final characteristic = _require(uuid);
    final value = await characteristic.read().timeout(
      NordicProtocolConstants.requestTimeout,
      onTimeout: () => throw NordicProtocolTimeoutException(uuid),
    );
    if (uuid != NordicUuids.lockState) {
      debugPrint('[BXP-Nordic] read $uuid: ${hexString(value)} (raw: $value)');
    }
    return value;
  }

  Future<void> _writeCharacteristic(String uuid, List<int> data) {
    return _enqueueRequest(() => _writeCharacteristicDirect(uuid, data));
  }

  Future<void> _writeCharacteristicDirect(String uuid, List<int> data) async {
    final characteristic = _require(uuid);
    final withoutResponse = uuid == NordicUuids.params ||
        (!characteristic.properties.write && characteristic.properties.writeWithoutResponse);
    if (uuid == NordicUuids.params) {
      debugPrint('[BXP-Nordic] write param: ${hexString(data)} (raw: $data)');
    } else {
      debugPrint('[BXP-Nordic] write $uuid: ${hexString(data)}');
    }
    await characteristic.write(data, withoutResponse: withoutResponse);
  }

  Future<void> _subscribe(String uuid, void Function(List<int>) onData) async {
    final characteristic = _require(uuid);
    await characteristic.setNotifyValue(true);
    await _notifySubscriptions[uuid]?.cancel();
    _notifySubscriptions[uuid] = characteristic.onValueReceived.listen(onData);
  }

  Future<T> _enqueueRequest<T>(Future<T> Function() action) {
    final task = _requestChain.then((_) => action());
    _requestChain = task.then((_) {}, onError: (_) {});
    return task;
  }

  void _putChar(BluetoothService service, String uuid) {
    final characteristic = _findCharacteristic(service, uuid);
    if (characteristic != null) {
      _characteristics[uuid] = characteristic;
    }
  }

  BluetoothCharacteristic _require(String uuid) {
    final characteristic = _characteristics[uuid];
    if (characteristic == null) {
      throw NordicProtocolException('Characteristic $uuid unavailable');
    }
    return characteristic;
  }

  BluetoothService? _findService(List<BluetoothService> services, String uuid) {
    final target = Guid(uuid);
    for (final service in services) {
      if (service.uuid == target) {
        return service;
      }
    }
    return null;
  }

  BluetoothCharacteristic? _findCharacteristic(BluetoothService service, String uuid) {
    final target = Guid(uuid);
    for (final characteristic in service.characteristics) {
      if (characteristic.uuid == target) {
        return characteristic;
      }
    }
    return null;
  }

  void _listenConnectionState(BluetoothDevice device) {
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _disconnectController.add(NordicDisconnectEvent.generic);
      }
    });
  }

  Future<void> _clearSubscriptions() async {
    await _connectionStateSubscription?.cancel();
    _connectionStateSubscription = null;
    for (final subscription in _notifySubscriptions.values) {
      await subscription.cancel();
    }
    _notifySubscriptions.clear();
    final pendingParam = _pendingParamCompleter;
    if (pendingParam != null && !pendingParam.isCompleted) {
      pendingParam.completeError(NordicProtocolException('Connection closed'));
    }
    _pendingParamCompleter = null;
    _pendingParamKey = null;
  }
}

/// The beacon is an MK Sensor (M1P) tag, not a BeaconX Pro.
class MkSensorDetectedException implements Exception {
  const MkSensorDetectedException();

  @override
  String toString() => 'MK Sensor tag';
}

class NordicProtocolException implements Exception {
  NordicProtocolException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Device is locked; disconnect and prompt for password (native lock_state == 0x00).
class NordicPasswordRequiredException implements Exception {
  const NordicPasswordRequiredException();

  @override
  String toString() => 'Password required';
}

class NordicProtocolTimeoutException extends TimeoutException {
  NordicProtocolTimeoutException(String requestKey)
      : super(requestKey, NordicProtocolConstants.requestTimeout);
}
