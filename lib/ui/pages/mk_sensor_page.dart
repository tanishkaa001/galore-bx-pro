import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../ble/ble_log.dart';
import '../../mk/mk_tag.dart';
import '../widgets/ble_password_dialog.dart';
import '../widgets/device_detail/settings_widgets.dart';

/// Control page for MK Sensor (M1P) beacons: blink the LED, ring the buzzer.
class MkSensorPage extends StatefulWidget {
  const MkSensorPage({super.key, required this.deviceId, required this.mac});

  final String deviceId;
  final String mac;

  @override
  State<MkSensorPage> createState() => _MkSensorPageState();
}

class _MkSensorPageState extends State<MkSensorPage> {
  late final MkTag _tag = MkTag(BluetoothDevice.fromId(widget.deviceId));
  String _status = 'Connecting...';
  bool _ready = false;
  bool _busy = false;

  final _ledTime = TextEditingController(text: '3');
  final _ledInterval = TextEditingController(text: '10');
  final _buzzerTime = TextEditingController(text: '3');
  final _buzzerInterval = TextEditingController(text: '10');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _connect());
  }

  void _set(String status, {bool? ready}) {
    if (!mounted) return;
    setState(() {
      _status = status;
      if (ready != null) _ready = ready;
    });
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _connect() async {
    _set('Connecting...', ready: false);
    try {
      await _tag.open();
      if (await _tag.isPasswordRequired()) {
        while (mounted) {
          _set('Password required');
          final password = await showBlePasswordDialog(context: context);
          if (password == null) {
            if (mounted) Navigator.of(context).pop();
            return;
          }
          _set('Checking password...');
          if (await _tag.login(password)) break;
          _toast('Password incorrect');
        }
      }
      _set('Connected', ready: true);
    } catch (e) {
      _set('Not connected: $e', ready: false);
    }
  }

  Future<void> _remind({required bool led}) async {
    final timeText = (led ? _ledTime : _buzzerTime).text.trim();
    final intervalText = (led ? _ledInterval : _buzzerInterval).text.trim();
    final seconds = int.tryParse(timeText);
    final steps = int.tryParse(intervalText);
    if (seconds == null || steps == null || seconds < 1 || seconds > 600 || steps < 1 || steps > 100) {
      _toast('Time must be 1-600 and interval 1-100');
      return;
    }
    FocusScope.of(context).unfocus();
    if (!_tag.isConnected) {
      await _connect();
      if (!_ready) return;
    }
    setState(() => _busy = true);
    try {
      final ok = await _tag.remind(led: led, seconds: seconds, intervalSteps: steps);
      _toast(ok
          ? (led ? 'LED is blinking' : 'Buzzer is ringing')
          : 'Beacon refused the command');
    } catch (e) {
      _toast('Failed: $e');
      if (!_tag.isConnected) _set('Disconnected - press Remind to reconnect', ready: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _tag.close();
    _ledTime.dispose();
    _ledInterval.dispose();
    _buzzerTime.dispose();
    _buzzerInterval.dispose();
    super.dispose();
  }

  Widget _card({
    required String title,
    required String timeLabel,
    required String intervalLabel,
    required TextEditingController time,
    required TextEditingController interval,
    required bool led,
  }) {
    return SettingsCard(
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          SettingsLabelRow(label: timeLabel, child: SettingsTextField(controller: time, width: 80)),
          SettingsLabelRow(label: intervalLabel, child: SettingsTextField(controller: interval, width: 80)),
          Align(
            alignment: Alignment.centerRight,
            child: BlueValueButton(
              text: _busy ? 'Sending...' : 'Remind',
              onTap: _busy ? null : () => _remind(led: led),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'MK Sensor',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: Row(
              children: [
                Icon(
                  _ready ? Icons.bluetooth_connected : Icons.bluetooth_searching,
                  color: _ready ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('MAC: ${widget.mac}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(_status),
                    ],
                  ),
                ),
                if (!_ready)
                  TextButton(onPressed: _connect, child: const Text('Retry')),
              ],
            ),
          ),
          _card(
            title: 'LED Notification (red)',
            timeLabel: 'Blinking Time (s)',
            intervalLabel: 'Blinking Interval (x100 ms)',
            time: _ledTime,
            interval: _ledInterval,
            led: true,
          ),
          _card(
            title: 'Buzzer Notification',
            timeLabel: 'Ringing Time (s)',
            intervalLabel: 'Ringing Interval (x100 ms)',
            time: _buzzerTime,
            interval: _buzzerInterval,
            led: false,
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
                        Clipboard.setData(ClipboardData(text: BleLog.lines.value.join('\n')));
                        _toast('Log copied');
                      },
                      child: const Text('Copy'),
                    ),
                  ],
                ),
                ValueListenableBuilder<List<String>>(
                  valueListenable: BleLog.lines,
                  builder: (context, lines, _) => SelectableText(
                    lines.isEmpty ? 'No log yet' : lines.reversed.take(40).join('\n'),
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
