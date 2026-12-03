enum NordicParamsKey {
  getDeviceMac(0x20),
  getAxisParams(0x21),
  setAxisParams(0x31),
  getStorageCondition(0x22),
  setStorageCondition(0x32),
  getThPeriod(0x23),
  setThPeriod(0x33),
  setThEmpty(0x24),
  getDeviceTime(0x25),
  getNewManufacturerName(0x2A),
  setNewManufacturerName(0x3A),
  getNewFirmwareVersion(0x2B),
  setNewFirmwareVersion(0x3B),
  getNewSoftwareVersion(0x2C),
  setNewSoftwareVersion(0x3C),
  getNewHardwareVersion(0x2D),
  setNewHardwareVersion(0x3D),
  getNewProductMode(0x2E),
  setNewProductMode(0x3E),
  getResponsePackageSwitch(0x2F),
  setResponsePackageSwitch(0x3F),
  getNewProductDate(0x4E),
  setNewProductDate(0x5E),
  setDeviceTime(0x35),
  getButtonPower(0x28),
  setButtonPower(0x38),
  getTriggerData(0x29),
  setTriggerData(0x39),
  getIBeaconUuid(0x64),
  setIBeaconUuid(0x65),
  getIBeaconInfo(0x66),
  setIBeaconInfo(0x67),
  getConnectable(0x90),
  setConnectable(0x89),
  setClose(0x26),
  getHwResetEnable(0x48),
  setHwResetEnable(0x58),
  setLightSensorEmpty(0x46),
  getTriggerLedNotification(0x47),
  setTriggerLedNotification(0x57),
  getEffectiveClickInterval(0x4D),
  setEffectiveClickInterval(0x5D),
  getRemoteLedAlarmParams(0x61),
  setRemoteLedAlarmParams(0x71),
  getRemoteBuzzerAlarmParams(0x62),
  setRemoteBuzzerAlarmParams(0x72),
  setError(0x0D);

  const NordicParamsKey(this.code);

  final int code;
}

enum SlotFrameType {
  tlm('TLM', 0x20),
  uid('UID', 0x00),
  url('URL', 0x10),
  ibeacon('iBeacon', 0x50),
  device('Device info', 0x40),
  noData('No data', 0xFF),
  axis('3-axis Acc', 0x60),
  th('T&H', 0x70);

  const SlotFrameType(this.label, this.code);

  final String label;
  final int code;

  static SlotFrameType? fromCode(int code) {
    for (final type in SlotFrameType.values) {
      if (type.code == code) {
        return type;
      }
    }
    return null;
  }

  /// Parse 6 slot type bytes from characteristic E62A0005.
  static List<SlotFrameType?> parseList(List<int> bytes) {
    return List.generate(6, (index) {
      if (index >= bytes.length) {
        return null;
      }
      return fromCode(bytes[index] & 0xFF);
    });
  }

  static String labelForByte(int byte) {
    return fromCode(byte)?.label ?? 'Unknown';
  }
}

enum NordicSlot {
  /// A3C87502 slot channel: 0~5 (native SlotEnum.SLOT_1 = 0).
  slot1(0),
  slot2(1),
  slot3(2),
  slot4(3),
  slot5(4),
  slot6(5);

  const NordicSlot(this.slotNumber);

  final int slotNumber;
}
