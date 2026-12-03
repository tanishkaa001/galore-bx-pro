import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../../theme/device_detail_theme.dart';

class DeviceTab extends StatefulWidget {
  const DeviceTab({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<DeviceTab> createState() => DeviceTabState();
}

class DeviceTabState extends State<DeviceTab> {
  @override
  Widget build(BuildContext context) {
    if (!widget.session.isDeviceTabLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    final info = widget.session.deviceInfo;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _infoCard('Manufacturer', info.manufacturer),
        _infoCard('Device Model', info.model),
        _infoCard('Product Date', info.productDate),
        _infoCard('Hardware Version', info.hardwareVersion),
        _infoCard('Firmware Version', info.firmwareVersion),
        _infoCard('Software Version', info.softwareVersion),
        _infoCard('Battery', info.batteryMv > 0 ? '${info.batteryMv}mV' : 'N/A'),
        _infoCard('MAC Address', info.mac),
        _infoCard('Connectable', info.connectable ? 'ON' : 'OFF'),
        _infoCard('Device Type', _deviceTypeLabel(info.deviceType)),
      ],
    );
  }

  String _deviceTypeLabel(int type) {
    final parts = <String>[];
    if ((type & 1) != 0) parts.add('3-Axis');
    if ((type & 2) != 0) parts.add('T&H');
    if ((type & 4) != 0) parts.add('Light');
    return parts.isEmpty ? 'None' : parts.join(', ');
  }

  Widget _infoCard(String label, String value) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            color: DeviceDetailTheme.textSecondary,
          ),
        ),
        subtitle: Text(
          value.isEmpty ? 'N/A' : value,
          style: const TextStyle(
            fontSize: 16,
            color: Color(0xFF333333),
          ),
        ),
      ),
    );
  }
}
