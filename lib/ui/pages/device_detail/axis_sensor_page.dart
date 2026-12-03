import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/device_detail/bottom_picker_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class AxisSensorPage extends StatefulWidget {
  const AxisSensorPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<AxisSensorPage> createState() => _AxisSensorPageState();
}

class _AxisSensorPageState extends State<AxisSensorPage> {
  var _scaleIndex = 0;
  var _rateIndex = 0;
  var _sensitivity = 10.0;
  var _x = '--';
  var _y = '--';
  var _z = '--';
  var _syncing = false;
  StreamSubscription<List<int>>? _axisSub;

  static const _scales = ['±2g', '±4g', '±8g', '±16g'];
  static const _rates = ['1Hz', '10Hz', '25Hz', '50Hz', '100Hz'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      final response = await widget.session.client.readParam(NordicParamsKey.getAxisParams);
      if (response.data.length >= 3) {
        _rateIndex = response.data[0].clamp(0, 4);
        _scaleIndex = response.data[1].clamp(0, 3);
        _sensitivity = response.data[2] * 0.1;
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> _toggleSync() async {
    if (_syncing) {
      await widget.session.client.disableAxisNotify();
      await _axisSub?.cancel();
      _axisSub = null;
    } else {
      await widget.session.client.enableAxisNotify();
      _axisSub = widget.session.client.axisNotifyEvents.listen((value) {
        if (value.length < 6 || !mounted) return;
        setState(() {
          _x = hexString(value.sublist(0, 2));
          _y = hexString(value.sublist(2, 4));
          _z = hexString(value.sublist(4, 6));
        });
      });
    }
    setState(() => _syncing = !_syncing);
  }

  Future<void> _save() async {
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setAxisParams,
        data: [_rateIndex, _scaleIndex, (_sensitivity * 10).round()],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved successfully')),
      );
    });
  }

  @override
  void dispose() {
    _axisSub?.cancel();
    widget.session.client.disableAxisNotify();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: '3-axis Sensor',
      showSave: true,
      onSave: _save,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: SettingsNavRow(
              title: _syncing ? 'Stop Sync' : 'Start Sync',
              trailing: 'X:$_x Y:$_y Z:$_z',
              onTap: _toggleSync,
            ),
          ),
          SettingsCard(
            child: SettingsNavRow(
              title: 'Scale',
              trailing: _scales[_scaleIndex],
              onTap: () async {
                final picked = await showBottomPicker(
                  context: context,
                  options: _scales,
                  selectedIndex: _scaleIndex,
                );
                if (picked != null && mounted) setState(() => _scaleIndex = picked);
              },
            ),
          ),
          SettingsCard(
            child: SettingsNavRow(
              title: 'Data Rate',
              trailing: _rates[_rateIndex],
              onTap: () async {
                final picked = await showBottomPicker(
                  context: context,
                  options: _rates,
                  selectedIndex: _rateIndex,
                );
                if (picked != null && mounted) setState(() => _rateIndex = picked);
              },
            ),
          ),
          SettingsCard(
            child: SettingsSliderRow(
              label: 'Sensitivity',
              value: _sensitivity,
              min: 0.1,
              max: 25.5,
              suffix: '${_sensitivity.toStringAsFixed(1)}g',
              onChanged: (v) => setState(() => _sensitivity = v),
            ),
          ),
        ],
      ),
    );
  }
}
