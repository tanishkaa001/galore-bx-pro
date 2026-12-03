import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../theme/app_theme.dart';
import '../../widgets/device_detail/settings_widgets.dart';
import 'axis_sensor_page.dart';
import 'light_sensor_page.dart';
import 'th_sensor_page.dart';

class SensorConfigPage extends StatelessWidget {
  const SensorConfigPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  Widget build(BuildContext context) {
    final deviceType = session.deviceInfo.deviceType;

    return DetailScaffold(
      title: 'Sensor Config',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if ((deviceType & 1) != 0)
            SettingsCard(
              child: SettingsNavRow(
                title: '3-axis accelerometer',
                onTap: () => Navigator.of(context).push(
                  AppTheme.slidePageRoute(AxisSensorPage(session: session)),
                ),
              ),
            ),
          if ((deviceType & 2) != 0)
            SettingsCard(
              child: SettingsNavRow(
                title: 'T&H sensor',
                onTap: () => Navigator.of(context).push(
                  AppTheme.slidePageRoute(ThSensorPage(session: session)),
                ),
              ),
            ),
          if ((deviceType & 4) != 0)
            SettingsCard(
              child: SettingsNavRow(
                title: 'Light sensor',
                onTap: () => Navigator.of(context).push(
                  AppTheme.slidePageRoute(LightSensorPage(session: session)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
