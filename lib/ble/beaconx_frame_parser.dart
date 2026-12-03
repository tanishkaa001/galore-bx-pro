import 'dart:math';

import '../models/beaconx_info.dart';
import 'nordic_param_helpers.dart';

class BeaconXUidFrame {
  const BeaconXUidFrame({
    required this.rangingData,
    required this.namespace,
    required this.instanceId,
  });

  final String rangingData;
  final String namespace;
  final String instanceId;
}

class BeaconXUrlFrame {
  const BeaconXUrlFrame({
    required this.rangingData,
    required this.url,
  });

  final String rangingData;
  final String url;
}

class BeaconXTlmFrame {
  const BeaconXTlmFrame({
    required this.vbatt,
    required this.temp,
    required this.advCount,
    required this.runningTime,
  });

  final String vbatt;
  final String temp;
  final String advCount;
  final String runningTime;
}

class BeaconXiBeaconFrame {
  const BeaconXiBeaconFrame({
    required this.uuid,
    required this.major,
    required this.minor,
    required this.rangingData,
    required this.proximityState,
    required this.txPower,
  });

  final String uuid;
  final String major;
  final String minor;
  final String rangingData;
  final String proximityState;
  final String txPower;
}

class BeaconXThFrame {
  const BeaconXThFrame({
    required this.rangingData,
    required this.txPower,
    required this.temperature,
    required this.humidity,
  });

  final String rangingData;
  final String txPower;
  final String temperature;
  final String humidity;
}

class BeaconXAxisFrame {
  const BeaconXAxisFrame({
    required this.rangingData,
    required this.txPower,
    required this.dataRate,
    required this.scale,
    required this.sensitivity,
    required this.acceleration,
  });

  final String rangingData;
  final String txPower;
  final String dataRate;
  final String scale;
  final String sensitivity;
  final String acceleration;
}

class BeaconXFrameParser {
  BeaconXFrameParser._();

  static const _urlSchemes = {
    0x00: 'http://www.',
    0x01: 'https://www.',
    0x02: 'http://',
    0x03: 'https://',
  };

  static const _urlExpansions = {
    0x00: '.com/',
    0x01: '.org/',
    0x02: '.edu/',
    0x03: '.net/',
    0x04: '.info/',
    0x05: '.biz/',
    0x06: '.gov/',
    0x07: '.com',
    0x08: '.org',
    0x09: '.edu',
    0x0a: '.net',
    0x0b: '.info',
    0x0c: '.biz',
    0x0d: '.gov',
  };

  static const _axisRates = [
    '1Hz',
    '10Hz',
    '25Hz',
    '50Hz',
    '100Hz',
    '200Hz',
    '400Hz',
    '1344Hz',
    '1620Hz',
    '5376Hz',
  ];

  static const _axisScales = ['±2g', '±4g', '±8g', '±16g'];

  static BeaconXUidFrame parseUid(String data) {
    final rssi0m = int.parse(data.substring(2, 4), radix: 16);
    return BeaconXUidFrame(
      rangingData: _signedByteString(rssi0m),
      namespace: data.substring(4, 24).toUpperCase(),
      instanceId: data.substring(24, 36).toUpperCase(),
    );
  }

  static BeaconXUrlFrame parseUrl(String data) {
    final rssi0m = int.parse(data.substring(2, 4), radix: 16);
    final scheme = _urlSchemes[int.parse(data.substring(4, 6), radix: 16)] ?? '';
    final expansionCode = int.parse(data.substring(data.length - 2), radix: 16);
    final expansion = _urlExpansions[expansionCode] ?? '';
    final content = expansion.isEmpty
        ? _hexToAscii(data.substring(6))
        : '${_hexToAscii(data.substring(6, data.length - 2))}$expansion';
    return BeaconXUrlFrame(
      rangingData: _signedByteString(rssi0m),
      url: '$scheme$content',
    );
  }

  static BeaconXTlmFrame parseTlm(String data) {
    final vbatt = int.parse(data.substring(4, 8), radix: 16).toString();
    final temp1 = int.parse(data.substring(8, 10), radix: 16);
    final temp2 = int.parse(data.substring(10, 12), radix: 16);
    final tempInt = temp1 > 128 ? temp1 - 256 : temp1;
    final temperature = (tempInt + temp2 / 256.0).toStringAsFixed(1);
    final advCount = int.parse(data.substring(12, 20), radix: 16).toString();
    var seconds = int.parse(data.substring(20, 28), radix: 16) * 0.1;
    final day = seconds ~/ (60 * 60 * 24);
    seconds -= day * 60 * 60 * 24;
    final hours = seconds ~/ (60 * 60);
    seconds -= hours * 60 * 60;
    final minutes = seconds ~/ 60;
    seconds -= minutes * 60;
    return BeaconXTlmFrame(
      vbatt: vbatt,
      temp: '$temperature°C',
      advCount: advCount,
      runningTime: '${day}d${hours}h${minutes}m${seconds.toStringAsFixed(1)}s',
    );
  }

  static BeaconXiBeaconFrame parseIBeacon({
    required int rssi,
    required String data,
    required int type,
    int? txPower,
  }) {
    final frame = BeaconXiBeaconFrame(
      uuid: '',
      major: '',
      minor: '',
      rangingData: '0',
      proximityState: 'Unknown',
      txPower: txPower == null ? 'N/A' : '${txPower}dBm',
    );
    if (type == BeaconXValidDataTypes.ibeacon && data.length == 46) {
      final rssi1m = int.parse(data.substring(2, 4), radix: 16);
      final uuid = _formatUuid(data.substring(6, 38));
      final major = int.parse(data.substring(38, 42), radix: 16).toString();
      final minor = int.parse(data.substring(42, 46), radix: 16).toString();
      return BeaconXiBeaconFrame(
        uuid: uuid,
        major: major,
        minor: minor,
        rangingData: _signedByteString(rssi1m),
        proximityState: _proximityState(rssi, rssi1m),
        txPower: txPower == null ? 'N/A' : '${txPower}dBm',
      );
    }
    if (type == BeaconXValidDataTypes.ibeaconApple && data.length == 46) {
      final uuid = _formatUuid(data.substring(4, 36));
      final major = int.parse(data.substring(36, 40), radix: 16).toString();
      final minor = int.parse(data.substring(40, 44), radix: 16).toString();
      final rssi1m = int.parse(data.substring(44, 46), radix: 16);
      return BeaconXiBeaconFrame(
        uuid: uuid,
        major: major,
        minor: minor,
        rangingData: _signedByteString(rssi1m),
        proximityState: _proximityState(rssi, rssi1m),
        txPower: 'N/A',
      );
    }
    return frame;
  }

  static BeaconXThFrame parseTh(String data, int? txPower) {
    final rssi0m = int.parse(data.substring(2, 4), radix: 16);
    final tempRaw = int.parse(data.substring(6, 10), radix: 16);
    final signedTemp = tempRaw > 32767 ? tempRaw - 65536 : tempRaw;
    final humidityRaw = int.parse(data.substring(10, 14), radix: 16);
    return BeaconXThFrame(
      rangingData: _signedByteString(rssi0m),
      txPower: txPower == null ? 'N/A' : '${txPower}dBm',
      temperature: (signedTemp * 0.1).toStringAsFixed(1),
      humidity: (humidityRaw * 0.1).toStringAsFixed(1),
    );
  }

  static BeaconXAxisFrame parseAxis({
    required int needParseData,
    required String data,
    int? txPower,
  }) {
    final rssi0m = int.parse(data.substring(2, 4), radix: 16);
    final rateIndex = int.parse(data.substring(6, 8), radix: 16);
    final scaleIndex = int.parse(data.substring(8, 10), radix: 16);
    final sensitivity = (int.parse(data.substring(10, 12), radix: 16) * 0.1).toStringAsFixed(1);
    final rate = rateIndex >= 0 && rateIndex < _axisRates.length
        ? _axisRates[rateIndex]
        : rateIndex.toString();
    final scale = scaleIndex >= 0 && scaleIndex < _axisScales.length
        ? _axisScales[scaleIndex]
        : scaleIndex.toString();
    String acceleration;
    if (needParseData == 1) {
      final scaleValue = scaleIndex == 3 ? 12.0 : pow(2, scaleIndex).toDouble();
      final x = _parseAxisSample(data.substring(12, 16), scaleValue);
      final y = _parseAxisSample(data.substring(16, 20), scaleValue);
      final z = _parseAxisSample(data.substring(20, 24), scaleValue);
      acceleration = 'X:${x}mg Y:${y}mg Z:${z}mg';
    } else {
      acceleration =
          'X:0x${data.substring(12, 16).toUpperCase()} Y:0x${data.substring(16, 20).toUpperCase()} Z:0x${data.substring(20, 24).toUpperCase()}';
    }
    return BeaconXAxisFrame(
      rangingData: _signedByteString(rssi0m),
      txPower: txPower == null ? 'N/A' : '${txPower}dBm',
      dataRate: rate,
      scale: scale,
      sensitivity: '${sensitivity}g',
      acceleration: acceleration,
    );
  }

  static int _parseAxisSample(String hex, double scale) {
    final bytes = hexToBytes(hex);
    var value = bytesToInt(bytes);
    if (value > 32767) {
      value -= 65536;
    }
    final shifted = value >> 4;
    return (shifted * (scale / 1000) * 1000).round();
  }

  static String _signedByteString(int value) {
    final signed = value > 127 ? value - 256 : value;
    return signed.toString();
  }

  static String _hexToAscii(String hex) {
    final buffer = StringBuffer();
    for (var i = 0; i < hex.length; i += 2) {
      buffer.writeCharCode(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return buffer.toString();
  }

  static String _formatUuid(String hex) {
    final lower = hex.toLowerCase();
    return '${lower.substring(0, 8)}-'
        '${lower.substring(8, 12)}-'
        '${lower.substring(12, 16)}-'
        '${lower.substring(16, 20)}-'
        '${lower.substring(20)}';
  }

  static String _proximityState(int rssi, int rssi1m) {
    final txPower = rssi1m > 127 ? rssi1m - 256 : rssi1m;
    final distance = _distance(rssi, txPower.abs());
    if (distance <= 0.1) {
      return 'Immediate';
    }
    if (distance <= 1.0) {
      return 'Near';
    }
    if (distance > 1.0) {
      return 'Far';
    }
    return 'Unknown';
  }

  static double _distance(int rssi, int txPower) {
    if (rssi == 0 || txPower == 0) {
      return -1;
    }
    final ratio = rssi / txPower;
    if (ratio < 1.0) {
      return pow(ratio, 10).toDouble();
    }
    return 0.89976 * pow(ratio, 7.7095) + 0.111;
  }
}
