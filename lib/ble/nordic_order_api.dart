import 'nordic_ble_client.dart';
import 'nordic_constants.dart';
import 'nordic_params_key.dart';
import 'nordic_slot_codec.dart';
import '../models/slot_data.dart';

class NordicOrderApi {
  NordicOrderApi(this.client);

  final NordicBleClient client;

  Future<SlotData> loadSlotDetail({
    required NordicSlot slot,
    required SlotFrameType frameType,
  }) async {
    await client.selectSlot(slot);
    final slotData = await client.readCharacteristicRaw(NordicUuids.advSlotData);
    final interval = await client.readCharacteristicRaw(NordicUuids.advInterval);
    final radioTx = await client.readCharacteristicRaw(NordicUuids.radioTxPower);
    final advTx = await client.readCharacteristicRaw(NordicUuids.advTxPower);
    final trigger = (await client.readParam(NordicParamsKey.getTriggerData)).raw;
    return NordicSlotCodec.parseSlotData(
      slot: slot,
      frameType: frameType,
      slotDataBytes: slotData,
      advIntervalBytes: interval,
      radioTxBytes: radioTx,
      advTxBytes: advTx,
      triggerBytes: trigger,
    );
  }

  Future<void> saveSlotDetail(SlotData data) async {
    await client.saveSlotData(data);
  }

  Future<List<SlotFrameType>> availableFrameTypes(int deviceType) {
    final types = <SlotFrameType>[
      SlotFrameType.tlm,
      SlotFrameType.uid,
      SlotFrameType.url,
      SlotFrameType.ibeacon,
      SlotFrameType.device,
      SlotFrameType.noData,
    ];
    if ((deviceType & 2) != 0) types.add(SlotFrameType.th);
    if ((deviceType & 1) != 0) types.add(SlotFrameType.axis);
    return Future.value(types);
  }
}
