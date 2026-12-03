import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/device_detail_theme.dart';
import '../../../widgets/ble_loading_overlay.dart';
import '../slot_detail_page.dart';

class SlotTab extends StatefulWidget {
  const SlotTab({super.key, required this.session});

  final NordicDeviceSession session;

  @override
  State<SlotTab> createState() => SlotTabState();
}

class SlotTabState extends State<SlotTab> {
  /// Overrides session slot types after editing a slot in detail page.
  List<SlotFrameType?>? _refreshedSlotTypes;

  List<SlotFrameType?> get _displaySlotTypes {
    if (_refreshedSlotTypes != null) {
      return _refreshedSlotTypes!;
    }
    if (widget.session.isSlotTabLoaded) {
      return widget.session.deviceInfo.slotTypes;
    }
    return List.filled(6, null);
  }

  Future<void> _openSlot(int slotIndex) async {
    final frameType = _displaySlotTypes[slotIndex] ?? SlotFrameType.noData;

    final refreshed = await Navigator.of(context).push<bool>(
      AppTheme.slidePageRoute(
        SlotDetailPage(
          session: widget.session,
          slotIndex: slotIndex,
          initialFrameType: frameType,
        ),
      ),
    );

    if (refreshed == true && mounted) {
      await runWithBleLoading(context, () async {
        final bytes = await widget.session.client.readSlotTypes();
        if (!mounted) {
          return;
        }
        setState(() => _refreshedSlotTypes = SlotFrameType.parseList(bytes));
      });
    }
  }

  String _slotTypeLabel(int index) {
    final types = _displaySlotTypes;
    if (index >= types.length) {
      return SlotFrameType.noData.label;
    }
    return types[index]?.label ?? SlotFrameType.noData.label;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (var i = 0; i < 6; i++)
          Card(
            color: Colors.white,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                'SLOT ${i + 1}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _slotTypeLabel(i),
                style: TextStyle(color: DeviceDetailTheme.textSecondary),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSlot(i),
            ),
          ),
      ],
    );
  }
}
