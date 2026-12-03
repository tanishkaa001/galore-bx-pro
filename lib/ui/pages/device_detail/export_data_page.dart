import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../ble/nordic.dart';
import '../../../../models/slot_data.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/common_confirm_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class ExportDataPage extends StatefulWidget {
  const ExportDataPage({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<ExportDataPage> createState() => _ExportDataPageState();
}

class _ExportDataPageState extends State<ExportDataPage> {
  final _records = <ThStoreRecord>[];
  var _syncing = false;
  StreamSubscription<List<int>>? _storeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startSync());
  }

  Future<void> _startSync() async {
    if (_syncing) return;
    await widget.session.client.enableStoreNotify();
    _storeSub = widget.session.client.storeNotifyEvents.listen((value) {
      final record = parseThStorePacket(value);
      if (record == null || !mounted) return;
      setState(() => _records.insert(0, record));
    });
    setState(() => _syncing = true);
  }

  Future<void> _stopSync() async {
    await _storeSub?.cancel();
    _storeSub = null;
    await widget.session.client.disableStoreNotify();
    setState(() => _syncing = false);
  }

  Future<void> _erase() async {
    final ok = await showCommonConfirmDialog(
      context: context,
      message: 'Erase all stored T&H data?',
    );
    if (!ok || !mounted) return;
    await runWithBleLoading(context, () async {
      await widget.session.client.writeParam(
        key: NordicParamsKey.setThEmpty,
        data: const [],
      );
      setState(() => _records.clear());
    });
  }

  Future<void> _export() async {
    if (_records.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/T&HDatas.txt';
    final content = _records.map((r) => r.line).join('\n');
    final file = File(path);
    await file.writeAsString(content);
    await Share.shareXFiles([XFile(path)], text: 'T&H Export');
  }

  @override
  void dispose() {
    _storeSub?.cancel();
    widget.session.client.disableStoreNotify();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'Export Data',
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: SettingsNavRow(
              title: _syncing ? 'Stop Sync' : 'Start Sync',
              trailing: '${_records.length} records',
              onTap: () => _syncing ? _stopSync() : _startSync(),
            ),
          ),
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total: ${_records.length}'),
                const SizedBox(height: 8),
                for (final record in _records.take(30))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(record.line),
                  ),
              ],
            ),
          ),
          SettingsCard(
            child: Row(
              children: [
                Expanded(child: BlueValueButton(text: 'Export', onTap: _export)),
                const SizedBox(width: 12),
                Expanded(child: BlueValueButton(text: 'Erase', onTap: _erase)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
