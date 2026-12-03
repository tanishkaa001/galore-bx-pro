import 'dart:async';

import 'package:flutter/material.dart';

import '../../ble/nordic.dart';
import '../../dfu/nordic_dfu_coordinator.dart';
import '../../ui/theme/device_detail_theme.dart';
import '../../ui/widgets/ble_loading_overlay.dart';
import '../../ui/widgets/common_confirm_dialog.dart';
import '../../viewmodels/ble_scan_view_model.dart';
import 'device_detail/tabs/device_tab.dart';
import 'device_detail/tabs/setting_tab.dart';
import 'device_detail/tabs/slot_tab.dart';

class DeviceDetailPage extends StatefulWidget {
  const DeviceDetailPage({
    super.key,
    required this.session,
    this.onInitialLoadComplete,
  });

  final NordicDeviceSession session;
  final VoidCallback? onInitialLoadComplete;

  @override
  State<DeviceDetailPage> createState() => _DeviceDetailPageState();
}

class _DeviceDetailPageState extends State<DeviceDetailPage> {
  int _tabIndex = 0;
  StreamSubscription<NordicDisconnectEvent>? _disconnectSub;
  StreamSubscription<NordicLockTimeoutEvent>? _lockTimeoutSub;
  var _disconnectDialogShown = false;
  var _manualBackInProgress = false;

  final _slotTabKey = GlobalKey<SlotTabState>();
  final _deviceTabKey = GlobalKey<DeviceTabState>();
  final _settingTabKey = GlobalKey<SettingTabState>();

  @override
  void initState() {
    super.initState();
    _disconnectSub = widget.session.client.disconnectEvents.listen(_onDisconnect);
    _lockTimeoutSub = widget.session.client.lockTimeoutEvents.listen(_onLockTimeout);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSlotTab());
  }

  Future<void> _loadSlotTab() async {
    try {
      await runWithBleLoading(context, () => widget.session.loadSlotTabData());
      if (mounted) setState(() {});
    } catch (error, stack) {
      debugPrint('[BXP-Nordic] loadSlotTab failed: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load slot data: $error')),
        );
      }
    } finally {
      widget.onInitialLoadComplete?.call();
    }
  }

  Future<void> _loadDeviceTab() async {
    if (widget.session.isDeviceTabLoaded) return;
    try {
      await runWithBleLoading(context, () => widget.session.loadDeviceTabData());
      if (mounted) setState(() {});
    } catch (error, stack) {
      debugPrint('[BXP-Nordic] loadDeviceTab failed: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load device info: $error')),
        );
      }
    }
  }

  Future<void> _loadSettingTab() async {
    if (widget.session.isSettingTabLoaded) return;
    try {
      await runWithBleLoading(context, () async {
        await widget.session.loadSettingTabData();
        await _settingTabKey.currentState?.loadTabData();
      });
      if (mounted) setState(() {});
    } catch (error, stack) {
      debugPrint('[BXP-Nordic] loadSettingTab failed: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load settings: $error')),
        );
      }
    }
  }

  void _selectTab(int index) {
    if (_tabIndex == index) return;
    setState(() => _tabIndex = index);
    if (index == 1) {
      unawaited(_loadSettingTab());
    } else if (index == 2) {
      unawaited(_loadDeviceTab());
    }
  }

  Future<void> _onDisconnect(NordicDisconnectEvent event) async {
    if (_manualBackInProgress ||
        NordicDfuCoordinator.inProgress ||
        _disconnectDialogShown ||
        !mounted) {
      return;
    }
    _disconnectDialogShown = true;
    await showCommonConfirmDialog(
      context: context,
      message: event.message,
      confirmText: 'OK',
      actionColor: BleScanViewModel.titleBarColor,
      barrierDismissible: false,
      showCancel: false,
      useRootNavigator: true,
    );
    if (!mounted) return;
    _disconnectSub?.cancel();
    await widget.session.disconnect();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _onLockTimeout(NordicLockTimeoutEvent event) async {
    if (_disconnectDialogShown || !mounted) {
      return;
    }
    _disconnectDialogShown = true;
    await showCommonConfirmDialog(
      context: context,
      message: 'Device locked due to inactivity. Please reconnect.',
      confirmText: 'OK',
      actionColor: BleScanViewModel.titleBarColor,
      barrierDismissible: false,
      showCancel: false,
      useRootNavigator: true,
    );
    if (!mounted) return;
    _disconnectSub?.cancel();
    _lockTimeoutSub?.cancel();
    await widget.session.disconnect();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _onBack() async {
    if (_manualBackInProgress) {
      return;
    }
    _manualBackInProgress = true;
    _disconnectSub?.cancel();
    _lockTimeoutSub?.cancel();
    await widget.session.disconnect();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disconnectSub?.cancel();
    _lockTimeoutSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      SlotTab(key: _slotTabKey, session: widget.session),
      SettingTab(key: _settingTabKey, session: widget.session),
      DeviceTab(key: _deviceTabKey, session: widget.session),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) {
          await _onBack();
        }
      },
      child: Scaffold(
        backgroundColor: DeviceDetailTheme.background,
        appBar: AppBar(
          toolbarHeight: 55,
          backgroundColor: BleScanViewModel.titleBarColor,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: _onBack,
          ),
          title: Text(
            widget.session.beaconInfo.name.isNotEmpty
                ? widget.session.beaconInfo.name
                : widget.session.deviceInfo.mac,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Container(
              color: BleScanViewModel.titleBarColor,
              child: Row(
                children: [
                  _tabButton(0, 'SLOT'),
                  _tabButton(1, 'SETTING'),
                  _tabButton(2, 'DEVICE'),
                ],
              ),
            ),
          ),
        ),
        body: IndexedStack(
          index: _tabIndex,
          children: tabs,
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final selected = _tabIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => _selectTab(index),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
