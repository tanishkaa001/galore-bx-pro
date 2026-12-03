import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../ble/nordic.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/common_confirm_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class LightSensorPage extends StatefulWidget {
  const LightSensorPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<LightSensorPage> createState() => _LightSensorPageState();
}

class _LightSensorPageState extends State<LightSensorPage> {
  var _status = 'N/A';
  var _deviceTime = '';
  var _syncing = false;
  final _records = <String>[];
  StreamSubscription<List<int>>? _lightSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      await widget.session.client.enableLightCurrentNotify();
      widget.session.client.lightCurrentEvents.listen((value) {
        if (!mounted || value.isEmpty) return;
        setState(() {
          _status = (value[0] & 1) == 1 ? 'Ambient light detected' : 'NOT detected';
        });
      });
      final current = await widget.session.client.readCharacteristicRaw(
        NordicUuids.lightSensorCurrent,
      );
      final time = await widget.session.client.readParam(NordicParamsKey.getDeviceTime);
      if (!mounted) return;
      if (current.isNotEmpty) {
        _status = (current[0] & 1) == 1 ? 'Ambient light detected' : 'NOT detected';
      }
      _deviceTime = formatDeviceTime(time.data);
      setState(() {});
    });
  }

  Future<void> _toggleSync() async {
    if (_syncing) {
      await widget.session.client.disableLightNotify();
      await _lightSub?.cancel();
      _lightSub = null;
    } else {
      _records.clear();
      await widget.session.client.enableLightNotify();
      _lightSub = widget.session.client.lightNotifyEvents.listen((value) {
        if (value.length < 7 || !mounted) return;
        final detected = (value[6] & 1) == 1;
        setState(() {
          _records.insert(0, '${DateTime.now()} ${detected ? "Detected" : "Not detected"}');
        });
      });
    }
    setState(() => _syncing = !_syncing);
  }

  Future<void> _erase() async {
    final ok = await showCommonConfirmDialog(
      context: context,
      message: 'Erase all light sensor data?',
    );
    if (!ok || !mounted) return;
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setLightSensorEmpty,
        data: const [],
      );
      setState(() => _records.clear());
    });
  }

  Future<void> _export() async {
    if (_records.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/light_sensor.txt';
    final file = File(path);
    await file.writeAsString(_records.join('\n'));
    await Share.shareXFiles([XFile(path)], text: 'Light sensor export');
  }

  Future<void> _updateTime() async {
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setDeviceTime,
        data: buildDeviceTimeBytes(DateTime.now()),
      );
      final time = await widget.session.client.readParam(NordicParamsKey.getDeviceTime);
      if (!mounted) return;
      setState(() => _deviceTime = formatDeviceTime(time.data));
    });
  }

  @override
  void dispose() {
    _lightSub?.cancel();
    widget.session.client.disableLightNotify();
    widget.session.client.disableLightCurrentNotify();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'Light Sensor',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(child: Text('Status: $_status')),
          SettingsCard(
            child: Row(
              children: [
                Expanded(child: Text('Device Time: $_deviceTime')),
                BlueValueButton(text: 'Update', onTap: _updateTime),
              ],
            ),
          ),
          SettingsCard(
            child: SettingsNavRow(
              title: _syncing ? 'Stop Sync' : 'Start Sync',
              onTap: _toggleSync,
            ),
          ),
          SettingsCard(
            child: Column(
              children: [
                for (final record in _records.take(20))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(record),
                  ),
                if (_records.isEmpty) const Text('No records'),
              ],
            ),
          ),
          SettingsCard(
            child: Row(
              children: [
                Expanded(
                  child: BlueValueButton(text: 'Export', onTap: _export),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BlueValueButton(text: 'Erase', onTap: _erase),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
