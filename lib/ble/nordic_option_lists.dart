class NordicTxPower {
  NordicTxPower._();

  static const values = [-40, -20, -16, -12, -8, -4, 0, 3, 4];

  static int fromOrdinal(int ordinal) {
    if (ordinal < 0 || ordinal >= values.length) {
      return 0;
    }
    return values[ordinal];
  }

  static int ordinalFromTxPower(int txPower) {
    final index = values.indexOf(txPower);
    return index >= 0 ? index : 6;
  }

  static String label(int txPower) => '${txPower}dBm';
}

class NordicUrlScheme {
  const NordicUrlScheme(this.code, this.prefix);

  final int code;
  final String prefix;

  static const schemes = [
    NordicUrlScheme(0x00, 'http://www.'),
    NordicUrlScheme(0x01, 'https://www.'),
    NordicUrlScheme(0x02, 'http://'),
    NordicUrlScheme(0x03, 'https://'),
  ];

  static NordicUrlScheme fromCode(int code) {
    return schemes.firstWhere(
      (s) => s.code == code,
      orElse: () => schemes[0],
    );
  }
}

enum NordicTriggerType {
  none(0, 'Off'),
  temperature(1, 'Temperature'),
  humidity(2, 'Humidity'),
  tapSingle(3, 'Single click'),
  tapDouble(4, 'Double click'),
  move(5, 'Movement'),
  light(6, 'Light detected'),
  tapTriple(7, 'Triple click'),
  tamper(8, 'Tamper detect');

  const NordicTriggerType(this.code, this.label);

  final int code;
  final String label;

  static NordicTriggerType? fromCode(int code) {
    for (final type in NordicTriggerType.values) {
      if (type.code == code) {
        return type;
      }
    }
    return null;
  }
}

const storageConditionLabels = [
  'Temperature',
  'Humidity',
  'T&H',
  'Time',
];

const remoteLedColors = ['Red', 'Green', 'Blue'];
