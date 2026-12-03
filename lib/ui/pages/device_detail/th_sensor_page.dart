import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/device_detail/bottom_picker_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';
import 'export_data_page.dart';

class ThSensorPage extends StatefulWidget {
  const ThSensorPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<ThSensorPage> createState() => _ThSensorPageState();
}

class _ThSensorPageState extends State<ThSensorPage> {
  final _periodController = TextEditingController();
  var _storage = ThStorageCondition();
  var _temperature = '--';
  var _humidity = '--';
  var _deviceTime = '';
  StreamSubscription<List<int>>? _thSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      await widget.session.client.enableThNotify();
      _thSub = widget.session.client.thNotifyEvents.listen(_onThNotify);
      final period = await widget.session.client.readParam(NordicParamsKey.getThPeriod);
      final storage = await widget.session.client.readParam(NordicParamsKey.getStorageCondition);
      final time = await widget.session.client.readParam(NordicParamsKey.getDeviceTime);
      if (!mounted) return;
      if (period.data.length >= 2) {
        _periodController.text = bytesToInt(period.data).toString();
      }
      _storage = ThStorageCondition.parse(storage.data);
      _deviceTime = formatDeviceTime(time.data);
      setState(() {});
    });
  }

  void _onThNotify(List<int> value) {
    if (value.length < 4) return;
    final temp = ((value[0] << 8) | value[1]);
    final signedTemp = temp > 32767 ? temp - 65536 : temp;
    final hum = ((value[2] << 8) | value[3]);
    if (!mounted) return;
    setState(() {
      _temperature = (signedTemp * 0.1).toStringAsFixed(1);
      _humidity = (hum * 0.1).toStringAsFixed(1);
    });
  }

  Future<void> _save() async {
    final period = int.tryParse(_periodController.text.trim());
    if (period == null || period < 1 || period > 65535) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Period must be 1~65535')),
      );
      return;
    }
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setThPeriod,
        data: [(period >> 8) & 0xFF, period & 0xFF],
      );
      await widget.session.client.writeParam(
        key: NordicParamsKey.setStorageCondition,
        data: _storage.buildPayload(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved successfully')),
      );
    });
  }

  Future<void> _pickStorageType() async {
    final picked = await showBottomPicker(
      context: context,
      options: storageConditionLabels,
      selectedIndex: _storage.type,
    );
    if (picked != null && mounted) {
      setState(() => _storage.type = picked);
    }
  }

  Future<void> _pickTempIndex({required bool combined}) async {
    final picked = await showBottomPicker(
      context: context,
      options: storageTempLabels,
      selectedIndex: _storage.tempIndex,
    );
    if (picked != null && mounted) {
      setState(() => _storage.tempIndex = picked);
    }
  }

  Future<void> _pickHumidityIndex() async {
    final picked = await showBottomPicker(
      context: context,
      options: storageHumidityLabels,
      selectedIndex: _storage.humidityIndex,
    );
    if (picked != null && mounted) {
      setState(() => _storage.humidityIndex = picked);
    }
  }

  Future<void> _pickTimeMinutes() async {
    final picked = await showBottomPicker(
      context: context,
      options: storageTimeLabels,
      selectedIndex: _storage.timeMinutes - 1,
    );
    if (picked != null && mounted) {
      setState(() => _storage.timeMinutes = picked + 1);
    }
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
    _thSub?.cancel();
    widget.session.client.disableThNotify();
    _periodController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'T&H Sensor',
      showSave: true,
      onSave: _save,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: Row(
              children: [
                Expanded(child: Text('Temperature: $_temperature°C')),
                Expanded(child: Text('Humidity: $_humidity%')),
              ],
            ),
          ),
          SettingsCard(
            child: SettingsLabelRow(
              label: 'Sampling Period (s)',
              child: SettingsTextField(controller: _periodController, width: 100),
            ),
          ),
          SettingsCard(
            child: Column(
              children: [
                SettingsNavRow(
                  title: 'Storage Condition',
                  trailing: storageConditionLabels[_storage.type],
                  onTap: _pickStorageType,
                ),
                const SettingsDivider(),
                ..._buildStorageValueRows(),
              ],
            ),
          ),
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
              title: 'Export Data',
              onTap: () => Navigator.of(context).push(
                AppTheme.slidePageRoute(ExportDataPage(session: widget.session)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStorageValueRows() {
    switch (_storage.type) {
      case 0:
        return [
          SettingsNavRow(
            title: 'Temperature',
            trailing: storageTempLabels[_storage.tempIndex],
            onTap: () => _pickTempIndex(combined: false),
          ),
        ];
      case 1:
        return [
          SettingsNavRow(
            title: 'Humidity',
            trailing: storageHumidityLabels[_storage.humidityIndex],
            onTap: _pickHumidityIndex,
          ),
        ];
      case 2:
        return [
          SettingsNavRow(
            title: 'Temperature',
            trailing: storageTempLabels[_storage.tempIndex],
            onTap: () => _pickTempIndex(combined: true),
          ),
          const SettingsDivider(),
          SettingsNavRow(
            title: 'Humidity',
            trailing: storageHumidityLabels[_storage.humidityIndex],
            onTap: _pickHumidityIndex,
          ),
        ];
      case 3:
        return [
          SettingsNavRow(
            title: 'Interval (min)',
            trailing: '${_storage.timeMinutes}',
            onTap: _pickTimeMinutes,
          ),
        ];
      default:
        return [];
    }
  }
}
