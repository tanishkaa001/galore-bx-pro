import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../../../dfu/nordic_dfu_coordinator.dart';
import '../../../../dfu/nordic_dfu_service.dart';
import '../../../../dfu/nordic_dfu_utils.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/ble_change_password_dialog.dart';
import '../../../widgets/ble_loading_overlay.dart';
import '../../../widgets/common_confirm_dialog.dart';
import '../../../widgets/device_detail/settings_widgets.dart';
import '../../../widgets/dfu_progress_dialog.dart';
import '../quick_switch_page.dart';
import '../remote_reminder_page.dart';
import '../sensor_config_page.dart';

class SettingTab extends StatefulWidget {
  const SettingTab({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<SettingTab> createState() => SettingTabState();
}

class SettingTabState extends State<SettingTab> {
  final _intervalController = TextEditingController();

  Future<void> loadTabData() async {
    await _loadEffectiveClickInterval();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadEffectiveClickInterval() async {
    try {
      final response = await widget.session.client.readParam(
        NordicParamsKey.getEffectiveClickInterval,
      );
      if (response.data.length >= 2) {
        final interval = (response.data[0] << 8) | response.data[1];
        _intervalController.text = (interval / 100).round().toString();
      }
    } catch (_) {}
  }

  Future<void> _saveEffectiveClickInterval() async {
    final text = _intervalController.text.trim();
    final interval = int.tryParse(text);
    if (interval == null || interval < 5 || interval > 15) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Effective click interval must be 5-15')),
      );
      return;
    }

    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setEffectiveClickInterval,
        data: [(interval * 100 >> 8) & 0xFF, (interval * 100) & 0xFF],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved successfully')),
      );
    });
  }

  Future<void> _turnOff() async {
    final confirmed = await showCommonConfirmDialog(
      context: context,
      message: 'Turn off the device?',
    );
    if (!confirmed || !mounted) return;
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setClose,
        data: const [],
      );
    });
  }

  Future<void> _changePassword() async {
    final password = await showBleChangePasswordDialog(context: context);
    if (password == null || !mounted) return;
    final oldPassword = widget.session.password;
    if (oldPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Current password unavailable. Reconnect with password.')),
      );
      return;
    }
    await runWithBleLoading(context, () async {
      await widget.session.client.changePassword(
        oldPassword: oldPassword,
        newPassword: password,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed successfully')),
      );
    });
  }

  Future<void> _factoryReset() async {
    final confirmed = await showCommonConfirmDialog(
      context: context,
      message: 'Are you sure you want to factory reset?',
    );
    if (!confirmed || !mounted) return;

    await runWithBleLoading(context, () async {
      await widget.session.client.factoryReset();
    });
  }

  Future<void> _startDfu() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result == null || result.files.single.path == null || !mounted) {
      return;
    }

    final zipPath = await prepareDfuZipPath(result.files.single.path!);
    final address = dfuConnectAddress(
      mac: widget.session.deviceInfo.mac,
      deviceId: widget.session.beaconInfo.deviceId,
    );
    final deviceName = widget.session.beaconInfo.name;

    // Native DeviceInfoActivity starts DFU while the BLE session is still connected.
    NordicDfuCoordinator.markStarted();

    if (!mounted) return;
    final progress = await showDfuProgressDialog(context);
    try {
      await NordicDfuService.start(
        address: address,
        filePath: zipPath,
        deviceName: deviceName,
        isUpgradeDisconnected: widget.session.deviceInfo.isUpgradeDisconnected,
        onStatus: progress.update,
        onProgress: (percent) => progress.update('Progress:$percent%'),
      );
      if (!mounted) return;
      closeDfuProgressDialog(context);
      await showCommonConfirmDialog(
        context: context,
        message: 'DFU completed. Please reconnect the device.',
        showCancel: false,
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (error) {
      if (!mounted) return;
      closeDfuProgressDialog(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$error')),
      );
    } finally {
      NordicDfuCoordinator.markFinished();
    }
  }

  void _open(Widget page) {
    Navigator.of(context).push(AppTheme.slidePageRoute(page));
  }

  Future<void> _openQuickSwitch() async {
    await Navigator.of(context).push(
      AppTheme.slidePageRoute(QuickSwitchPage(session: widget.session)),
    );
    if (!mounted) return;
    await runWithBleLoading(context, () async {
      final lockStateHex = await widget.session.client.readLockStateHex();
      widget.session.deviceInfo =
          widget.session.deviceInfo.copyWith(lockStateHex: lockStateHex);
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _intervalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.session.isSettingTabLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    final deviceType = widget.session.deviceInfo.deviceType;
    final showSensor = deviceType != 0;
    final passwordVerifyEnabled = widget.session.deviceInfo.passwordVerificationEnabled;
    final canModifyPassword = passwordVerifyEnabled && widget.session.password.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (showSensor)
          SettingsCard(
            child: SettingsNavRow(
              title: 'Sensor Config',
              onTap: () => _open(SensorConfigPage(session: widget.session)),
            ),
          ),
        SettingsCard(
          child: SettingsNavRow(
            title: 'Quick Switch',
            onTap: _openQuickSwitch,
          ),
        ),
        SettingsCard(
          child: SettingsNavRow(
            title: 'Remote Reminder',
            onTap: () => _open(RemoteReminderPage(session: widget.session)),
          ),
        ),
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Effective Click Interval (5-15)'),
              const SizedBox(height: 8),
              SettingsTextField(
                controller: _intervalController,
                width: 80,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: BlueValueButton(
                  text: 'Save',
                  onTap: _saveEffectiveClickInterval,
                ),
              ),
            ],
          ),
        ),
        if (canModifyPassword)
          SettingsCard(
            child: SettingsNavRow(
              title: 'Change Password',
              onTap: _changePassword,
            ),
          ),
        SettingsCard(
          child: SettingsNavRow(
            title: 'Turn Off',
            onTap: _turnOff,
          ),
        ),
        SettingsCard(
          child: SettingsNavRow(
            title: 'DFU',
            trailing: 'Firmware upgrade',
            onTap: _startDfu,
          ),
        ),
        if (passwordVerifyEnabled)
          SettingsCard(
            child: SettingsNavRow(
              title: 'Factory Reset',
              onTap: _factoryReset,
            ),
          ),
      ],
    );
  }
}
