import 'nordic_constants.dart';
import 'nordic_params_key.dart';

class NordicProtocolCodec {
  NordicProtocolCodec._();

  static bool isParamFrameHeader(int byte) {
    return byte == NordicProtocolConstants.frameHeader ||
        byte == NordicProtocolConstants.frameResponseHeader;
  }

  static List<int> buildReadFrame(NordicParamsKey key) {
    return [
      NordicProtocolConstants.frameHeader,
      key.code,
      0x00,
      0x00,
    ];
  }

  static List<int> buildWriteFrame({
    required NordicParamsKey key,
    required List<int> data,
  }) {
    return [
      NordicProtocolConstants.frameHeader,
      key.code,
      (data.length >> 8) & 0xFF,
      data.length & 0xFF,
      ...data,
    ];
  }

  static NordicParamResponse? parseResponse(List<int> value) {
    if (value.length < 4 || !isParamFrameHeader(value[0])) {
      return null;
    }
    final key = value[1] & 0xFF;
    final length = ((value[2] & 0xFF) << 8) | (value[3] & 0xFF);
    if (value.length < 4 + length) {
      return null;
    }
    return NordicParamResponse(
      key: key,
      data: value.sublist(4, 4 + length),
      raw: value,
    );
  }

  static bool isWriteSuccess(List<int> value, int key) {
    if (value.isEmpty) {
      return false;
    }
    if (isParamFrameHeader(value[0])) {
      return (value[1] & 0xFF) == key;
    }
    return true;
  }
}

class NordicParamResponse {
  const NordicParamResponse({
    required this.key,
    required this.data,
    required this.raw,
  });

  final int key;
  final List<int> data;
  final List<int> raw;
}
