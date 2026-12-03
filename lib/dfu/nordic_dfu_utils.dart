import 'dart:io';

Future<String> prepareDfuZipPath(String sourcePath) async {
  final file = File(sourcePath);
  if (!await file.exists()) {
    throw Exception('Firmware file not found');
  }
  return file.path;
}

/// Android DFU uses MAC; iOS nordic_dfu requires the platform BLE UUID (`deviceId`).
String dfuConnectAddress({
  required String mac,
  required String deviceId,
}) {
  if (Platform.isIOS) {
    return deviceId;
  }
  return mac;
}
