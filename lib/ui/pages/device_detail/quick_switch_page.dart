import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/common_confirm_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class QuickSwitchPage extends StatefulWidget {
  const QuickSwitchPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<QuickSwitchPage> createState() => _QuickSwitchPageState();
}

class _QuickSwitchPageState extends State<QuickSwitchPage> {
  var _connectable = false;
  var _buttonPower = false;
  var _hwReset = false;
  var _triggerLed = false;
  var _scanResponse = false;
  var _passwordVerify = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      final connectable = await widget.session.client.readCharacteristicRaw(
        NordicUuids.connectable,
      );
      final button = await widget.session.client.readParam(NordicParamsKey.getButtonPower);
      final hwReset = await widget.session.client.readParam(NordicParamsKey.getHwResetEnable);
      final triggerLed = await widget.session.client.readParam(
        NordicParamsKey.getTriggerLedNotification,
      );
      final lock = await widget.session.client.readLockState();
      if (!mounted) return;
      _connectable = connectable.isNotEmpty && connectable[0] == 1;
      _buttonPower = button.data.isNotEmpty && button.data[0] == 1;
      _hwReset = hwReset.data.isNotEmpty && hwReset.data[0] == 1;
      _triggerLed = triggerLed.data.isNotEmpty && triggerLed.data[0] == 1;
      _passwordVerify = lock == 1;
      if (widget.session.client.isNewVersion) {
        final scanResp = await widget.session.client.readParam(
          NordicParamsKey.getResponsePackageSwitch,
        );
        _scanResponse = scanResp.data.isNotEmpty && scanResp.data[0] == 1;
      }
      setState(() {});
    });
  }

  Future<void> _setConnectable(bool value) async {
    if (!value) {
      final ok = await showCommonConfirmDialog(
        context: context,
        message: 'Disable connectable?',
      );
      if (!ok) return;
    }
    await runWithBleLoading(context, () async {
      await widget.session.client.writeCharacteristicRaw(
        NordicUuids.connectable,
        [value ? 1 : 0],
      );
      if (mounted) setState(() => _connectable = value);
    });
  }

  Future<void> _setButtonPower(bool value) async {
    if (!value) {
      final ok = await showCommonConfirmDialog(
        context: context,
        message: 'Disable button power off?',
      );
      if (!ok) return;
    }
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setButtonPower,
        data: [value ? 1 : 0],
      );
      if (mounted) setState(() => _buttonPower = value);
    });
  }

  Future<void> _setHwReset(bool value) async {
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setHwResetEnable,
        data: [value ? 1 : 0],
      );
      if (mounted) setState(() => _hwReset = value);
    });
  }

  Future<void> _setTriggerLed(bool value) async {
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setTriggerLedNotification,
        data: [value ? 1 : 0],
      );
      if (mounted) setState(() => _triggerLed = value);
    });
  }

  Future<void> _setScanResponse(bool value) async {
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setResponsePackageSwitch,
        data: [value ? 1 : 0],
      );
      if (mounted) setState(() => _scanResponse = value);
    });
  }

  Future<void> _setPasswordVerify(bool value) async {
    if (!value) {
      final ok = await showCommonConfirmDialog(
        context: context,
        message: 'If password verification is disabled, no password is needed to connect.',
      );
      if (!ok || !mounted) return;
    }
    await runWithBleLoading(context, () async {
      await widget.session.client.setPasswordVerification(value);
      if (mounted) setState(() => _passwordVerify = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'Quick Switch',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: SettingsSwitchRow(
              label: 'Connectable',
              value: _connectable,
              onChanged: _setConnectable,
            ),
          ),
          SettingsCard(
            child: SettingsSwitchRow(
              label: 'Button Power Off',
              value: _buttonPower,
              onChanged: _setButtonPower,
            ),
          ),
          SettingsCard(
            child: SettingsSwitchRow(
              label: 'HW Reset Enable',
              value: _hwReset,
              onChanged: _setHwReset,
            ),
          ),
          SettingsCard(
            child: SettingsSwitchRow(
              label: 'Trigger LED Notify',
              value: _triggerLed,
              onChanged: _setTriggerLed,
            ),
          ),
          if (widget.session.client.isNewVersion)
            SettingsCard(
              child: SettingsSwitchRow(
                label: 'Scan Response Indicator',
                value: _scanResponse,
                onChanged: _setScanResponse,
              ),
            ),
          SettingsCard(
            child: SettingsSwitchRow(
              label: 'Password Verification',
              value: _passwordVerify,
              onChanged: _setPasswordVerify,
            ),
          ),
        ],
      ),
    );
  }
}
