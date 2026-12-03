import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Remembers which beacons are MK Sensor (M1P) tags, so the scan list can
/// show "MK Sensor" for them and CONNECT opens the right page.
class MkRegistry {
  MkRegistry._();

  static final Set<String> _ids = {};
  static File? _file;

  static String _key(String id) => id.trim().toUpperCase();

  static bool isMk(String id) => id.isNotEmpty && _ids.contains(_key(id));

  static Future<void> load() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/mk_sensors.txt');
      if (await _file!.exists()) {
        final text = await _file!.readAsString();
        _ids.addAll(text.split('\n').map(_key).where((s) => s.isNotEmpty));
      }
    } catch (_) {
      // Start with an empty list if the file can't be read.
    }
  }

  static void add(String id) {
    if (id.isEmpty || !_ids.add(_key(id))) return;
    _save();
  }

  static Future<void> _save() async {
    try {
      await _file?.writeAsString(_ids.join('\n'));
    } catch (_) {
      // Not critical: the tag is detected again on the next connect.
    }
  }
}
