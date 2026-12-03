import 'package:flutter/material.dart';

import '../../models/beaconx_info.dart';
import '../../viewmodels/ble_scan_view_model.dart';
import 'beaconx_valid_data_widgets.dart';
import '../../mk/mk_registry.dart';

class DeviceItem extends StatelessWidget {
  final BeaconXInfo device;
  final VoidCallback onConnect;

  const DeviceItem({super.key, required this.device, required this.onConnect});

  String get _scanIntervalLabel {
    if (device.scanIntervalMs <= 0) {
      return '<->N/A';
    }
    return '<->${device.scanIntervalMs}ms';
  }

  String get _batteryLabel =>
      device.batteryMv > 0 ? '${device.batteryMv}mV' : 'N/A';

  String get _txPowerLabel {
    if (!device.hasInfoFrame || device.txPower == null) {
      return 'Tx power:N/A';
    }
    return 'Tx power:${device.txPower}dBm';
  }

  String get _rangingDataLabel {
    if (!device.hasInfoFrame) {
      return 'Ranging data:N/A';
    }
    if (device.ambientLightState >= 0) {
      return device.ambientLightState > 0
          ? 'Ambient light detected'
          : 'Ambient light NOT detected';
    }
    if (device.rangingData != null) {
      final signed = device.rangingData! > 127
          ? device.rangingData! - 256
          : device.rangingData!;
      return 'Ranging data:${signed}dBm';
    }
    return 'Ranging data:N/A';
  }

  @override
  Widget build(BuildContext context) {
    final isMk = MkRegistry.isMk(device.deviceId) || MkRegistry.isMk(device.mac);
    final name = device.name.isNotEmpty && device.name != 'N/A'
        ? device.name
        : (isMk ? 'MK Sensor' : 'N/A');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Material(
        color: Colors.white,
        elevation: 1,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 40,
                    child: Column(
                      children: [
                        const Icon(
                          Icons.signal_cellular_alt,
                          color: BleScanViewModel.titleBarColor,
                          size: 20,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${device.rssi}dBm',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF666666),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ),
                  if (device.connectable || device.isOta)
                    SizedBox(
                      height: 35,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BleScanViewModel.titleBarColor,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 0,
                        ),
                        onPressed: onConnect,
                        child: Text(
                          device.isOta ? 'DFU' : 'CONNECT',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 40,
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/images/ic_battery.png',
                          width: 24,
                          height: 24,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _batteryLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF666666),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'MAC:${device.mac}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF666666),
                                ),
                              ),
                            ),
                            if (device.tamperState >= 0)
                              Text(
                                device.tamperState > 0
                                    ? 'Tamper alert'
                                    : 'Tamper normal',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF666666),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            if (device.hasInfoFrame) ...[
                              Text(
                                _txPowerLabel,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF666666),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _rangingDataLabel,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF666666),
                                  ),
                                ),
                              ),
                            ] else
                              const Spacer(),
                            Text(
                              _scanIntervalLabel,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF666666),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (device.sortedValidData.any((entry) {
                return entry.type != BeaconXValidDataTypes.info &&
                    entry.type != BeaconXValidDataTypes.ota;
              })) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Divider(height: 1, color: Color(0xFFE5E5E5)),
                ),
                BeaconXValidDataList(device: device),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
