import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

String _hex(List<int> v) =>
    v.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');

void _log(String text) => debugPrint('[BXP-Nordic] MK $text');

class MkTagException implements Exception {
  MkTagException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// MK Sensor protocol (M1P tags), service AA00.
///
/// Command: `EA <0=read|1=write> <key> <len> <data...>`
/// Reply:   `EB <flag> <key> <len> <result>` (result 0xAA = success),
/// on the same characteristic. Same protocol as MOKO's MKSensor app.
class MkTag {
  MkTag(this.device);

  final BluetoothDevice device;

  static const _keyPassword = 0x51;
  static const _keyVerifyPasswordEnable = 0x53;
  static const _keyLed = 0x61;
  static const _keyBuzzer = 0x62;
  static const _resultOk = 0xAA;

  BluetoothCharacteristic? _params;
  BluetoothCharacteristic? _password;
  BluetoothCharacteristic? _disconnect;
  final List<StreamSubscription<List<int>>> _subs = [];
  final Map<String, Completer<List<int>>> _replies = {};

  bool get isConnected => device.isConnected;

  static String _shortId(Guid g) {
    final full = g.str128.toLowerCase();
    return full.endsWith('-0000-1000-8000-00805f9b34fb') ? full.substring(4, 8) : full.substring(0, 8);
  }

  /// Connects and turns on notifications. Tries up to 3 times.
  Future<void> open() async {
    Object? lastError;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await _openOnce();
        return;
      } catch (e) {
        lastError = e;
        _log('connect attempt $attempt failed: $e');
        try {
          await device.disconnect();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
    }
    throw MkTagException('Could not connect: $lastError');
  }

  Future<void> _openOnce() async {
    _log('connecting to ${device.remoteId.str}');
    await device.connect(timeout: const Duration(seconds: 15), autoConnect: false, mtu: 247);
    if (Platform.isAndroid) {
      try {
        await device.requestConnectionPriority(connectionPriorityRequest: ConnectionPriority.high);
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));

    _params = null;
    _password = null;
    _disconnect = null;
    final services = await device.discoverServices();
    for (final s in services) {
      for (final c in s.characteristics) {
        switch (_shortId(c.characteristicUuid)) {
          case 'aa01':
            _params = c;
          case 'aa02':
            _disconnect = c;
          case 'aa04':
            _password = c;
        }
      }
    }
    if (_params == null) {
      throw MkTagException('This beacon has no MK Sensor channel (AA01)');
    }
    _log('channels: params=${_params != null} password=${_password != null}');
    await _listen(_params!);
    if (_password != null) await _listen(_password!);
    if (_disconnect != null) {
      try {
        await _listen(_disconnect!);
      } catch (_) {}
    }
  }

  Future<void> _listen(BluetoothCharacteristic c) async {
    final sub = c.onValueReceived.listen((v) => _onNotify(c, v));
    device.cancelWhenDisconnected(sub);
    _subs.add(sub);
    await c.setNotifyValue(true);
  }

  String _replyKey(BluetoothCharacteristic c, int flag, int key) =>
      '${c.characteristicUuid.str128}/$flag/$key';

  void _onNotify(BluetoothCharacteristic c, List<int> v) {
    _log('<- ${_hex(v)}');
    if (v.length >= 4 && v[0] == 0xEB) {
      final waiter = _replies.remove(_replyKey(c, v[1], v[2]));
      if (waiter != null && !waiter.isCompleted) waiter.complete(v);
    }
  }

  Future<List<int>> _request(BluetoothCharacteristic c, List<int> data) async {
    final key = _replyKey(c, data[1], data[2]);
    final done = Completer<List<int>>();
    _replies[key] = done;
    _log('-> ${_hex(data)}');
    try {
      await c.write(data, withoutResponse: !c.properties.write && c.properties.writeWithoutResponse);
      return await done.future.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      throw MkTagException('No reply from the beacon');
    } finally {
      if (identical(_replies[key], done)) _replies.remove(key);
    }
  }

  bool _ok(List<int> r) => r.length >= 5 && r[4] == _resultOk;

  /// True when the beacon asks for a password before it accepts commands.
  Future<bool> isPasswordRequired() async {
    final pw = _password;
    if (pw == null) return false;
    try {
      final r = await _request(pw, [0xEA, 0x00, _keyVerifyPasswordEnable, 0x00]);
      return r.length >= 5 && r[4] == 1;
    } on MkTagException {
      return true;
    }
  }

  Future<bool> login(String password) async {
    final pw = _password;
    if (pw == null) return true;
    final bytes = utf8.encode(password);
    if (bytes.isEmpty || bytes.length > 16) return false;
    return _ok(await _request(pw, [0xEA, 0x01, _keyPassword, bytes.length, ...bytes]));
  }

  /// Blinks the LED ([led] true) or rings the buzzer.
  /// [seconds] 1..600, [intervalSteps] 1..100 (each step = 100 ms).
  Future<bool> remind({required bool led, required int seconds, required int intervalSteps}) async {
    final c = _params;
    if (c == null) throw MkTagException('Not connected');
    final interval = intervalSteps * 100;
    final duration = seconds * 10;
    final r = await _request(c, [
      0xEA,
      0x01,
      led ? _keyLed : _keyBuzzer,
      0x05,
      led ? 0x03 : 0x0E,
      (interval >> 8) & 0xFF,
      interval & 0xFF,
      (duration >> 8) & 0xFF,
      duration & 0xFF,
    ]);
    return _ok(r);
  }

  Future<void> close() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    for (final w in _replies.values) {
      if (!w.isCompleted) w.completeError(MkTagException('Disconnected'));
    }
    _replies.clear();
    try {
      await device.disconnect();
    } catch (_) {}
  }
}
