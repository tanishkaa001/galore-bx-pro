import 'nordic_option_lists.dart';
import 'nordic_param_helpers.dart';
import 'nordic_params_key.dart';
import 'nordic_protocol_codec.dart';
import '../models/slot_data.dart';

class TriggerParams {
  TriggerParams({
    this.isAbove = true,
    this.thParam = 250,
    this.duration = 10,
    this.isStart = true,
    this.isAlwaysAdv = true,
  });

  bool isAbove;
  int thParam;
  int duration;
  bool isStart;
  bool isAlwaysAdv;

  static TriggerParams fromSlotTrigger(NordicTriggerType type, String hex) {
    final params = TriggerParams();
    if (hex.isEmpty) {
      return params;
    }
    final bytes = hexToBytes(hex);
    switch (type) {
      case NordicTriggerType.temperature:
      case NordicTriggerType.humidity:
        if (bytes.isNotEmpty) {
          params.isAbove = (bytes[0] & 0xFF) == 1;
        }
        if (bytes.length >= 3) {
          params.thParam = bytesToInt(bytes.sublist(1, 3));
        }
        if (bytes.length >= 4) {
          params.isStart = (bytes[3] & 0xFF) == 1;
        }
      case NordicTriggerType.move:
        if (bytes.length >= 3) {
          params.duration = bytesToInt(bytes.sublist(0, 2));
          params.isStart = (bytes[2] & 0xFF) == 2;
        }
      case NordicTriggerType.light:
        if (bytes.length >= 2) {
          params.duration = bytesToInt(bytes.sublist(0, 2));
        }
        if (bytes.length >= 3) {
          params.isAlwaysAdv = (bytes[2] & 0xFF) == 0;
        }
        if (bytes.length >= 4) {
          params.isStart = (bytes[3] & 0xFF) == 1;
        }
      case NordicTriggerType.tapSingle:
      case NordicTriggerType.tapDouble:
      case NordicTriggerType.tapTriple:
      case NordicTriggerType.tamper:
        if (bytes.length >= 3) {
          params.duration = bytesToInt(bytes.sublist(0, 2));
          params.isStart = (bytes[2] & 0xFF) == 1;
        }
      case NordicTriggerType.none:
        break;
    }
    return params;
  }

  List<int> buildFrame(NordicTriggerType type) {
    switch (type) {
      case NordicTriggerType.temperature:
        return NordicTriggerCodec.buildThTrigger(
          triggerType: 1,
          isAbove: isAbove,
          params: thParam,
          isStart: isStart,
        );
      case NordicTriggerType.humidity:
        return NordicTriggerCodec.buildThTrigger(
          triggerType: 2,
          isAbove: isAbove,
          params: thParam,
          isStart: isStart,
        );
      case NordicTriggerType.light:
        return NordicTriggerCodec.buildLightTrigger(
          duration: duration,
          isAlways: isAlwaysAdv,
          isStart: isStart,
        );
      case NordicTriggerType.move:
      case NordicTriggerType.tapSingle:
      case NordicTriggerType.tapDouble:
      case NordicTriggerType.tapTriple:
      case NordicTriggerType.tamper:
        return NordicTriggerCodec.buildTapMoveTrigger(
          triggerType: type.code,
          duration: duration,
          isStart: isStart,
        );
      case NordicTriggerType.none:
        return NordicTriggerCodec.buildClose();
    }
  }

  int get tempSliderValue => (thParam ~/ 10) + 20;

  set tempSliderValue(int value) => thParam = (value - 20) * 10;

  int get humiditySliderValue => thParam ~/ 10;

  set humiditySliderValue(int value) => thParam = value * 10;

  String get tempDisplay => '${tempSliderValue - 20}°C';

  String get humidityDisplay => '$humiditySliderValue%';
}

class NordicTriggerCodec {
  NordicTriggerCodec._();

  static List<int> buildClose() {
    return NordicProtocolCodec.buildWriteFrame(
      key: NordicParamsKey.setTriggerData,
      data: [0x00],
    );
  }

  static List<int> buildThTrigger({
    required int triggerType,
    required bool isAbove,
    required int params,
    required bool isStart,
  }) {
    return NordicProtocolCodec.buildWriteFrame(
      key: NordicParamsKey.setTriggerData,
      data: [
        triggerType,
        isAbove ? 0x01 : 0x02,
        (params >> 8) & 0xFF,
        params & 0xFF,
        isStart ? 0x01 : 0x02,
      ],
    );
  }

  static List<int> buildTapMoveTrigger({
    required int triggerType,
    required int duration,
    required bool isStart,
  }) {
    final startByte = triggerType == 5
        ? (isStart ? 0x02 : 0x01)
        : (isStart ? 0x01 : 0x02);
    return NordicProtocolCodec.buildWriteFrame(
      key: NordicParamsKey.setTriggerData,
      data: [
        triggerType,
        (duration >> 8) & 0xFF,
        duration & 0xFF,
        startByte,
      ],
    );
  }

  static List<int> buildLightTrigger({
    required int duration,
    required bool isAlways,
    required bool isStart,
  }) {
    return NordicProtocolCodec.buildWriteFrame(
      key: NordicParamsKey.setTriggerData,
      data: [
        0x06,
        (duration >> 8) & 0xFF,
        duration & 0xFF,
        isAlways ? 0x00 : 0x01,
        isStart ? 0x01 : 0x02,
      ],
    );
  }
}

int signedByteValue(int value) => value < 0 ? (256 + value) : value;

int toSignedByte(int value) => value > 127 ? value - 256 : value;

String formatDeviceTime(List<int> data) {
  if (data.length < 6) {
    return '';
  }
  final year = 2000 + (data[0] & 0xFF);
  return '$year-${data[1]}-${data[2]} ${data[3]}:${data[4]}:${data[5]}';
}

List<int> buildDeviceTimeBytes(DateTime time) {
  return [
    time.year - 2000,
    time.month,
    time.day,
    time.hour,
    time.minute,
    time.second,
  ];
}

ThStoreRecord? parseThStorePacket(List<int> value) {
  if (value.length == 10) {
    final temp = ((value[2] << 8) | value[3]);
    final signedTemp = temp > 32767 ? temp - 65536 : temp;
    final humidity = ((value[4] << 8) | value[5]);
    return ThStoreRecord(
      time: _formatStoreTime(value.sublist(0, 2)),
      temperature: (signedTemp * 0.1).toStringAsFixed(1),
      humidity: (humidity * 0.1).toStringAsFixed(1),
    );
  }
  return null;
}

String _formatStoreTime(List<int> bytes) {
  if (bytes.length < 2) return '';
  final minutes = (bytes[0] << 8) | bytes[1];
  return '${minutes ~/ 60}h${minutes % 60}m';
}
