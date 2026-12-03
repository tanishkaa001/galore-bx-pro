class NordicUuids {
  NordicUuids._();

  static const deviceInfoService = '0000180a-0000-1000-8000-00805f9b34fb';
  static const modelNumber = '00002a24-0000-1000-8000-00805f9b34fb';
  static const serialNumber = '00002a25-0000-1000-8000-00805f9b34fb';
  static const firmwareRevision = '00002a26-0000-1000-8000-00805f9b34fb';
  static const hardwareRevision = '00002a27-0000-1000-8000-00805f9b34fb';
  static const softwareRevision = '00002a28-0000-1000-8000-00805f9b34fb';
  static const manufacturerName = '00002a29-0000-1000-8000-00805f9b34fb';

  static const customService = 'e62a0001-1362-4f28-9327-f5b74e970801';
  static const params = 'e62a0002-1362-4f28-9327-f5b74e970801';
  static const lockedNotify = 'e62a0003-1362-4f28-9327-f5b74e970801';
  static const deviceType = 'e62a0004-1362-4f28-9327-f5b74e970801';
  static const slotType = 'e62a0005-1362-4f28-9327-f5b74e970801';
  static const battery = 'e62a0006-1362-4f28-9327-f5b74e970801';
  static const disconnect = 'e62a0007-1362-4f28-9327-f5b74e970801';
  static const threeAxisNotify = 'e62a0008-1362-4f28-9327-f5b74e970801';
  static const thNotify = 'e62a0009-1362-4f28-9327-f5b74e970801';
  static const storeNotify = 'e62a000a-1362-4f28-9327-f5b74e970801';
  static const lightSensorNotify = 'e62a000b-1362-4f28-9327-f5b74e970801';
  static const lightSensorCurrent = 'e62a000c-1362-4f28-9327-f5b74e970801';

  static const eddystoneService = 'a3c87500-8ed3-4bdf-8a39-a01bebede295';
  static const advSlot = 'a3c87502-8ed3-4bdf-8a39-a01bebede295';
  static const advInterval = 'a3c87503-8ed3-4bdf-8a39-a01bebede295';
  static const radioTxPower = 'a3c87504-8ed3-4bdf-8a39-a01bebede295';
  static const advTxPower = 'a3c87505-8ed3-4bdf-8a39-a01bebede295';
  static const lockState = 'a3c87506-8ed3-4bdf-8a39-a01bebede295';
  static const unlock = 'a3c87507-8ed3-4bdf-8a39-a01bebede295';
  static const advSlotData = 'a3c8750a-8ed3-4bdf-8a39-a01bebede295';
  static const resetDevice = 'a3c8750b-8ed3-4bdf-8a39-a01bebede295';
  static const connectable = 'a3c8750c-8ed3-4bdf-8a39-a01bebede295';

  static const otaService = '00001530-1212-efde-1523-785feabcd123';
}

class NordicProtocolConstants {
  NordicProtocolConstants._();

  static const frameHeader = 0xEA;
  static const frameResponseHeader = 0xEB;
  static const requestTimeout = Duration(seconds: 3);
  static const connectTotalTimeout = Duration(seconds: 50);
  static const connectMaxAttempts = 5;
  static const connectRetryDelayMs = 500;
}

class BeaconXFrameTypes {
  BeaconXFrameTypes._();

  static const uid = 0x00;
  static const url = 0x10;
  static const tlm = 0x20;
  static const info = 0x40;
  static const ibeacon = 0x50;
  static const axis = 0x60;
  static const th = 0x70;
  static const ibeaconApple = 0x02;
  static const ota = 0x100;
}
