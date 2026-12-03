import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ble/beaconx_frame_parser.dart';
import '../../models/beaconx_info.dart';

class BeaconXValidDataList extends StatelessWidget {
  const BeaconXValidDataList({super.key, required this.device});

  final BeaconXInfo device;

  @override
  Widget build(BuildContext context) {
    final entries = device.sortedValidData.where((entry) {
      return entry.type != BeaconXValidDataTypes.info &&
          entry.type != BeaconXValidDataTypes.ota;
    }).toList();
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        for (final entry in entries) _BeaconXValidDataSection(device: device, entry: entry),
      ],
    );
  }
}

class _BeaconXValidDataSection extends StatelessWidget {
  const _BeaconXValidDataSection({required this.device, required this.entry});

  final BeaconXInfo device;
  final BeaconXValidData entry;

  @override
  Widget build(BuildContext context) {
    switch (entry.type) {
      case BeaconXValidDataTypes.uid:
        return _buildUid();
      case BeaconXValidDataTypes.url:
        return _buildUrl(context);
      case BeaconXValidDataTypes.tlm:
        return _buildTlm();
      case BeaconXValidDataTypes.ibeacon:
      case BeaconXValidDataTypes.ibeaconApple:
        return _buildIBeacon();
      case BeaconXValidDataTypes.th:
        return _buildTh();
      case BeaconXValidDataTypes.axis:
        return _buildAxis();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildUid() {
    final uid = BeaconXFrameParser.parseUid(entry.dataHex);
    return _BeaconXDataBlock(
      title: 'UID',
      rows: [
        _DataRow('RSSI@0m', '${uid.rangingData}dBm'),
        _DataRow('Namespace ID', '0x${uid.namespace}'),
        _DataRow('Instance ID', '0x${uid.instanceId}'),
      ],
    );
  }

  Widget _buildUrl(BuildContext context) {
    final url = BeaconXFrameParser.parseUrl(entry.dataHex);
    return _BeaconXDataBlock(
      title: 'URL',
      rows: [
        _DataRow('RSSI@0m', '${url.rangingData}dBm'),
        _DataRow(
          'URL link',
          url.url,
          valueColor: const Color(0xFF0099FF),
          underline: true,
          onTap: () => _openUrl(context, url.url),
        ),
      ],
    );
  }

  Widget _buildTlm() {
    final tlm = BeaconXFrameParser.parseTlm(entry.dataHex);
    return _BeaconXDataBlock(
      title: 'Unencrypted TLM',
      rows: [
        _DataRow('Battery voltage', '${tlm.vbatt}mV'),
        _DataRow('Chip temperature', tlm.temp),
        _DataRow('ADV count', tlm.advCount),
        _DataRow('Running time', tlm.runningTime),
      ],
    );
  }

  Widget _buildIBeacon() {
    final ibeacon = BeaconXFrameParser.parseIBeacon(
      rssi: device.rssi,
      data: entry.dataHex,
      type: entry.type,
      txPower: entry.txPower,
    );
    return _BeaconXDataBlock(
      title: 'iBeacon',
      rows: [
        _DataRow('UUID', ibeacon.uuid),
        _DataRow('Major', ibeacon.major),
        _DataRow('Minor', ibeacon.minor),
        _DataRow('RSSI@1m', '${ibeacon.rangingData}dBm'),
        _DataRow('Proximity state', ibeacon.proximityState),
        _DataRow('Tx power', ibeacon.txPower),
      ],
    );
  }

  Widget _buildTh() {
    final th = BeaconXFrameParser.parseTh(entry.dataHex, entry.txPower);
    return _BeaconXDataBlock(
      title: 'Temperature & Humidity',
      rows: [
        _DataRow('Tx power', th.txPower),
        _DataRow('Ranging data', '${th.rangingData}dBm'),
        _DataRow('Temperature', '${th.temperature}°C'),
        _DataRow('Humidity', '${th.humidity}%RH'),
      ],
    );
  }

  Widget _buildAxis() {
    final axis = BeaconXFrameParser.parseAxis(
      needParseData: device.needParseData,
      data: entry.dataHex,
      txPower: entry.txPower,
    );
    return _BeaconXDataBlock(
      title: '3-axis accelerometer',
      rows: [
        _DataRow('Tx power', axis.txPower),
        _DataRow('Ranging data', '${axis.rangingData}dBm'),
        _DataRow('Sampling rate', axis.dataRate),
        _DataRow('Full-scale', axis.scale),
        _DataRow('Motion threshold', axis.sensitivity),
        _DataRow('Acceleration', axis.acceleration),
      ],
    );
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return;
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open $url')),
      );
    }
  }
}

class _BeaconXDataBlock extends StatelessWidget {
  const _BeaconXDataBlock({required this.title, required this.rows});

  final String title;
  final List<_DataRow> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF0099FF),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333),
                ),
              ),
            ],
          ),
          for (final row in rows) _BeaconXDataRow(row: row),
        ],
      ),
    );
  }
}

class _DataRow {
  const _DataRow(
    this.label,
    this.value, {
    this.valueColor = const Color(0xFF666666),
    this.underline = false,
    this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool underline;
  final VoidCallback? onTap;
}

class _BeaconXDataRow extends StatelessWidget {
  const _BeaconXDataRow({required this.row});

  final _DataRow row;

  @override
  Widget build(BuildContext context) {
    final valueStyle = TextStyle(
      fontSize: 12,
      color: row.valueColor,
      decoration: row.underline ? TextDecoration.underline : null,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 3, left: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              row.label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF999999)),
            ),
          ),
          Expanded(
            child: row.onTap == null
                ? Text(row.value, style: valueStyle)
                : GestureDetector(
                    onTap: row.onTap,
                    child: Text(row.value, style: valueStyle),
                  ),
          ),
        ],
      ),
    );
  }
}
