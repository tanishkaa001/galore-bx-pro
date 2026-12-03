import 'nordic_option_lists.dart';
import 'nordic_param_helpers.dart';
import 'nordic_params_key.dart';
import '../models/slot_data.dart';

class NordicSlotCodec {
  NordicSlotCodec._();

  static SlotData parseSlotData({
    required NordicSlot slot,
    required SlotFrameType frameType,
    required List<int> slotDataBytes,
    required List<int> advIntervalBytes,
    required List<int> radioTxBytes,
    required List<int> advTxBytes,
    required List<int> triggerBytes,
  }) {
    final data = SlotData(slot: slot, frameType: frameType);
    data.advInterval = advIntervalBytes.isEmpty ? 1000 : bytesToInt(advIntervalBytes);
    data.txPower = radioTxBytes.isEmpty ? 0 : _signedByte(radioTxBytes[0]);
    if (frameType == SlotFrameType.ibeacon) {
      data.rssi1m = advTxBytes.isEmpty ? -59 : _signedByte(advTxBytes[0]);
    } else {
      data.rssi0m = advTxBytes.isEmpty ? 0 : _signedByte(advTxBytes[0]);
    }

    if (slotDataBytes.isNotEmpty) {
      final frameCode = slotDataBytes[0] & 0xFF;
      final hex = hexString(slotDataBytes);
      switch (SlotFrameType.fromCode(frameCode) ?? frameType) {
        case SlotFrameType.uid:
          if (hex.length >= 36) {
            data.namespace = hex.substring(4, 24);
            data.instanceId = hex.substring(24);
          }
        case SlotFrameType.url:
          if (slotDataBytes.length > 3) {
            data.urlSchemeCode = slotDataBytes[2] & 0xFF;
            data.urlContent = hex.substring(6);
          }
        case SlotFrameType.device:
          data.deviceName = bytesToAscii(slotDataBytes.sublist(1));
        case SlotFrameType.ibeacon:
          if (slotDataBytes.length >= 21) {
            data.iBeaconUuid = hex.substring(2, 34);
            data.major = hex.substring(34, 38);
            data.minor = hex.substring(38, 42);
          }
        default:
          break;
      }
    }

    if (triggerBytes.length > 4) {
      data.triggerType = NordicTriggerType.fromCode(triggerBytes[4] & 0xFF) ??
          NordicTriggerType.none;
      if (data.triggerType != NordicTriggerType.none) {
        data.triggerDataHex = hexString(triggerBytes.sublist(5));
      }
    }

    return data;
  }

  static List<int> buildSlotPayload(SlotData data) {
    switch (data.frameType) {
      case SlotFrameType.uid:
        return hexToBytes(
          data.frameType.code.toRadixString(16).padLeft(2, '0') +
              data.namespace +
              data.instanceId,
        );
      case SlotFrameType.url:
        return hexToBytes(
          data.frameType.code.toRadixString(16).padLeft(2, '0') +
              data.urlSchemeCode.toRadixString(16).padLeft(2, '0') +
              data.urlContent,
        );
      case SlotFrameType.tlm:
      case SlotFrameType.th:
      case SlotFrameType.axis:
        return [data.frameType.code];
      case SlotFrameType.device:
        return [data.frameType.code, ...data.deviceName.codeUnits];
      case SlotFrameType.ibeacon:
        return hexToBytes(
          data.frameType.code.toRadixString(16).padLeft(2, '0') +
              data.iBeaconUuid +
              data.major.padLeft(4, '0') +
              data.minor.padLeft(4, '0'),
        );
      case SlotFrameType.noData:
        return [0xFF];
    }
  }

  static List<int> buildAdvIntervalBytes(int displayValue) {
    final ms = displayValue * 100;
    return [(ms >> 8) & 0xFF, ms & 0xFF];
  }

  static int _signedByte(int value) => value > 127 ? value - 256 : value;
}
