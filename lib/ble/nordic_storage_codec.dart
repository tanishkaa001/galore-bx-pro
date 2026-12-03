import 'nordic_option_lists.dart';
import 'nordic_param_helpers.dart';

class ThStorageCondition {
  ThStorageCondition({
    this.type = 0,
    this.tempIndex = 0,
    this.humidityIndex = 0,
    this.timeMinutes = 1,
  });

  int type;
  int tempIndex;
  int humidityIndex;
  int timeMinutes;

  static ThStorageCondition parse(List<int> data) {
    final condition = ThStorageCondition();
    if (data.isEmpty) {
      return condition;
    }
    condition.type = data[0] & 0xFF;
    switch (condition.type) {
      case 0:
        if (data.length >= 3) {
          condition.tempIndex = bytesToInt(data.sublist(1, 3)) ~/ 5;
        }
      case 1:
        if (data.length >= 3) {
          condition.humidityIndex = bytesToInt(data.sublist(1, 3)) ~/ 5;
        }
      case 2:
        if (data.length >= 5) {
          condition.tempIndex = bytesToInt(data.sublist(1, 3)) ~/ 5;
          condition.humidityIndex = bytesToInt(data.sublist(3, 5)) ~/ 5;
        }
      case 3:
        if (data.length >= 2) {
          condition.timeMinutes = data[1] & 0xFF;
        }
    }
    return condition;
  }

  List<int> buildPayload() {
    switch (type) {
      case 0:
        final value = tempIndex * 5;
        return [0, (value >> 8) & 0xFF, value & 0xFF];
      case 1:
        final value = humidityIndex * 5;
        return [1, (value >> 8) & 0xFF, value & 0xFF];
      case 2:
        final temp = tempIndex * 5;
        final humidity = humidityIndex * 5;
        return [
          2,
          (temp >> 8) & 0xFF,
          temp & 0xFF,
          (humidity >> 8) & 0xFF,
          humidity & 0xFF,
        ];
      case 3:
        return [3, timeMinutes & 0xFF];
      default:
        return [0, 0, 0];
    }
  }

  String summary() {
    switch (type) {
      case 0:
        return storageTempLabels[tempIndex.clamp(0, storageTempLabels.length - 1)];
      case 1:
        return storageHumidityLabels[humidityIndex.clamp(0, storageHumidityLabels.length - 1)];
      case 2:
        final temp = storageTempLabels[tempIndex.clamp(0, storageTempLabels.length - 1)];
        final humidity =
            storageHumidityLabels[humidityIndex.clamp(0, storageHumidityLabels.length - 1)];
        return '$temp / $humidity';
      case 3:
        return '$timeMinutes min';
      default:
        return storageConditionLabels[type.clamp(0, storageConditionLabels.length - 1)];
    }
  }
}

final storageTempLabels = List<String>.generate(
  121,
  (index) => (index * 0.5).toStringAsFixed(1),
);

final storageHumidityLabels = List<String>.generate(
  191,
  (index) => (index * 0.5).toStringAsFixed(1),
);

final storageTimeLabels = List<String>.generate(255, (index) => '${index + 1}');
