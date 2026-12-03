import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../ble/nordic.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/device_detail/bottom_picker_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class RemoteReminderPage extends StatefulWidget {
  const RemoteReminderPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<RemoteReminderPage> createState() => _RemoteReminderPageState();
}

class _RemoteReminderPageState extends State<RemoteReminderPage> {
  var _ledColorIndex = 0;
  final _ledTimeController = TextEditingController(text: '3');
  final _ledIntervalController = TextEditingController(text: '10');
  final _buzzerTimeController = TextEditingController(text: '3');
  final _buzzerIntervalController = TextEditingController(text: '10');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Some BeaconX Pro firmware does not answer reminder commands. A missing
  /// answer is not a failure: the beacon still blinks or rings.
  Future<List<int>?> _readOrNull(NordicParamsKey key) async {
    try {
      final response = await widget.session.client.readParam(key);
      return response.data;
    } on TimeoutException {
      return null;
    } on NordicProtocolException {
      return null;
    }
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      final led = await _readOrNull(NordicParamsKey.getRemoteLedAlarmParams);
      final buzzer = await _readOrNull(NordicParamsKey.getRemoteBuzzerAlarmParams);
      if (!mounted) return;
      if (led != null && led.length >= 5) {
        _ledColorIndex = (led[0] - 3).clamp(0, 2);
        _ledIntervalController.text = bytesToInt(led.sublist(1, 3)).toString();
        _ledTimeController.text = (bytesToInt(led.sublist(3, 5)) / 10).round().toString();
      }
      if (buzzer != null && buzzer.length >= 6) {
        _buzzerIntervalController.text = bytesToInt(buzzer.sublist(2, 4)).toString();
        _buzzerTimeController.text = (bytesToInt(buzzer.sublist(4, 6)) / 10).round().toString();
      }
      setState(() {});
    });
  }

  /// Sends a reminder on every channel the beacon has. BeaconX Pro beacons
  /// use the params channel; M1P (MK Sensor) beacons use channel AA01.
  /// Returns false only when the beacon is gone or says no.
  Future<bool> _sendReminder(
    NordicParamsKey key,
    List<int> data, {
    required bool led,
    required int seconds,
    required int intervalSteps,
  }) async {
    final client = widget.session.client;
    var ok = false;
    var answered = false;
    try {
      ok = await client.writeParam(key: key, data: data);
      answered = true;
    } on TimeoutException {
      // No answer from the beacon: the command was still delivered.
      ok = true;
    } catch (e) {
      debugPrint('[BXP-Nordic] reminder error: $e');
    }
    if (!answered) {
      // Second try with a confirmed Bluetooth write.
      try {
        await client.writeParamsConfirmed(
          NordicProtocolCodec.buildWriteFrame(key: key, data: data),
        );
      } catch (e) {
        debugPrint('[BXP-Nordic] confirmed write error: $e');
      }
    }
    if (client.hasMkSensorChannel) {
      try {
        ok = await client.mkRemind(
              led: led,
              seconds: seconds,
              intervalSteps: intervalSteps,
              password: widget.session.password,
            ) ||
            ok;
      } catch (e) {
        debugPrint('[BXP-Nordic] MK reminder error: $e');
      }
    }
    return ok;
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _remindLed() async {
    final time = int.tryParse(_ledTimeController.text.trim());
    final interval = int.tryParse(_ledIntervalController.text.trim());
    if (time == null || interval == null || time < 1 || time > 600 || interval < 1 || interval > 100) {
      _showMessage('Blinking time must be 1-600 and interval 1-100');
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await runWithBleLoading(context, () => _sendReminder(
          NordicParamsKey.setRemoteLedAlarmParams,
          [
            _ledColorIndex + 3,
            (interval >> 8) & 0xFF,
            interval & 0xFF,
            (time * 10 >> 8) & 0xFF,
            (time * 10) & 0xFF,
          ],
          led: true,
          seconds: time,
          intervalSteps: interval,
        ));
    _showMessage(ok ? 'LED reminder sent' : 'LED reminder failed. Reconnect and try again.');
  }

  Future<void> _remindBuzzer() async {
    final time = int.tryParse(_buzzerTimeController.text.trim());
    final interval = int.tryParse(_buzzerIntervalController.text.trim());
    if (time == null || interval == null || time < 1 || time > 600 || interval < 1 || interval > 100) {
      _showMessage('Ringing time must be 1-600 and interval 1-100');
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await runWithBleLoading(context, () => _sendReminder(
          NordicParamsKey.setRemoteBuzzerAlarmParams,
          [
            0x0F,
            0xA0,
            (interval >> 8) & 0xFF,
            interval & 0xFF,
            (time * 10 >> 8) & 0xFF,
            (time * 10) & 0xFF,
          ],
          led: false,
          seconds: time,
          intervalSteps: interval,
        ));
    _showMessage(ok ? 'Buzzer reminder sent' : 'Buzzer reminder failed. Reconnect and try again.');
  }

  @override
  void dispose() {
    _ledTimeController.dispose();
    _ledIntervalController.dispose();
    _buzzerTimeController.dispose();
    _buzzerIntervalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'Remote Reminder',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: Column(
              children: [
                const Text('LED Notification', style: TextStyle(fontWeight: FontWeight.w700)),
                SettingsNavRow(
                  title: 'Color',
                  trailing: remoteLedColors[_ledColorIndex],
                  onTap: () async {
                    final picked = await showBottomPicker(
                      context: context,
                      options: remoteLedColors,
                      selectedIndex: _ledColorIndex,
                    );
                    if (picked != null && mounted) setState(() => _ledColorIndex = picked);
                  },
                ),
                SettingsLabelRow(
                  label: 'Blinking Time (s)',
                  child: SettingsTextField(controller: _ledTimeController, width: 80),
                ),
                SettingsLabelRow(
                  label: 'Blinking Interval',
                  child: SettingsTextField(controller: _ledIntervalController, width: 80),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: BlueValueButton(text: 'Remind', onTap: _remindLed),
                ),
              ],
            ),
          ),
          SettingsCard(
            child: Column(
              children: [
                const Text('Buzzer Notification', style: TextStyle(fontWeight: FontWeight.w700)),
                SettingsLabelRow(
                  label: 'Ringing Time (s)',
                  child: SettingsTextField(controller: _buzzerTimeController, width: 80),
                ),
                SettingsLabelRow(
                  label: 'Ringing Interval',
                  child: SettingsTextField(controller: _buzzerIntervalController, width: 80),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: BlueValueButton(text: 'Remind', onTap: _remindBuzzer),
                ),
              ],
            ),
          ),
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Bluetooth log', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: '${BleLog.services.value}\n${BleLog.lines.value.join('\n')}'));
                        _showMessage('Log copied');
                      },
                      child: const Text('Copy'),
                    ),
                  ],
                ),
                ValueListenableBuilder<String>(
                  valueListenable: BleLog.services,
                  builder: (context, services, _) => SelectableText(
                    services.isEmpty ? 'Beacon services: unknown' : 'Beacon services:\n$services',
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
                const Divider(),
                ValueListenableBuilder<List<String>>(
                  valueListenable: BleLog.lines,
                  builder: (context, lines, _) => SelectableText(
                    lines.isEmpty ? 'No log yet' : lines.reversed.take(60).join('\n'),
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
