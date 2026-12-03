import 'package:flutter/foundation.dart';

/// Keeps the last Bluetooth log lines so they can be shown inside the app.
class BleLog {
  BleLog._();

  static final lines = ValueNotifier<List<String>>(const []);

  static void add(String line) {
    final now = DateTime.now();
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final next = [...lines.value, '$time ${line.replaceFirst('[BXP-Nordic] ', '')}'];
    lines.value = next.length > 120 ? next.sublist(next.length - 120) : next;
  }

  /// Bluetooth services and characteristics of the connected beacon.
  static final services = ValueNotifier<String>('');

  static void clear() => lines.value = const [];
}
