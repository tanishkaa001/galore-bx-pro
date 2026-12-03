import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nordic_dfu/nordic_dfu.dart';

class NordicDfuException implements Exception {
  NordicDfuException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NordicDfuService {
  NordicDfuService._();

  static const _androidChannel = MethodChannel('com.moko.ft.nordic/dfu');
  static const _androidEvents = EventChannel('com.moko.ft.nordic/dfu_events');

  static Future<void> start({
    required String address,
    required String filePath,
    String? deviceName,
    bool isUpgradeDisconnected = false,
    void Function(String status)? onStatus,
    void Function(int percent)? onProgress,
  }) async {
    if (Platform.isAndroid) {
      return _startAndroidNative(
        address: address,
        filePath: filePath,
        deviceName: deviceName,
        isUpgradeDisconnected: isUpgradeDisconnected,
        onStatus: onStatus,
        onProgress: onProgress,
      );
    }
    final completer = Completer<void>();
    var connectAttempts = 0;
    var finished = false;

    void finishError(Object error) {
      if (finished) return;
      finished = true;
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    }

    void finishSuccess() {
      if (finished) return;
      finished = true;
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    onStatus?.call('Waiting...');
    debugPrint('[BXP-Nordic DFU] start address=$address file=$filePath');

    NordicDfu()
        .startDfu(
          address,
          filePath,
          darwinParameters: Platform.isIOS
              ? const DarwinParameters(
                  forceScanningForNewAddressInLegacyDfu: true,
                  alternativeAdvertisingNameEnabled: true,
                )
              : const DarwinParameters(),
          androidParameters: const AndroidParameters(
            keepBond: false,
            disableNotification: true,
            startAsForegroundService: false,
          ),
          dfuEventHandler: DfuEventHandler(
            onDeviceConnecting: (_) {
              connectAttempts++;
              onStatus?.call('Connecting...');
              if (connectAttempts > 3) {
                onStatus?.call('Error:DFU Failed');
                NordicDfu().abortDfu();
                finishError(NordicDfuException('Error:DFU Failed'));
              }
            },
            onDfuProcessStarting: (_) => onStatus?.call('DfuProcessStarting...'),
            onEnablingDfuMode: (_) => onStatus?.call('EnablingDfuMode...'),
            onFirmwareValidating: (_) => onStatus?.call('FirmwareValidating...'),
            onProgressChanged: (_, percent, speed, avgSpeed, currentPart, partsTotal) {
              void _ = (speed, avgSpeed, currentPart, partsTotal);
              onProgress?.call(percent);
              onStatus?.call('Progress:$percent%');
            },
            onDfuAborted: (_) {
              onStatus?.call('DfuAborted...');
              finishError(NordicDfuException('DfuAborted'));
            },
            onError: (address, error, errorType, message) {
              void _ = (address, error, errorType);
              debugPrint('[BXP-Nordic DFU] error: $message');
              finishError(
                NordicDfuException(
                  message.isEmpty ? 'Opps!DFU Failed. Please try again!' : message,
                ),
              );
            },
            onDfuCompleted: (_) => finishSuccess(),
          ),
        )
        .then((_) => finishSuccess())
        .catchError((Object error) {
      debugPrint('[BXP-Nordic DFU] startDfu failed: $error');
      if (error is NordicDfuException) {
        finishError(error);
      } else if (error is PlatformException) {
        finishError(NordicDfuException(error.message ?? 'Opps!DFU Failed. Please try again!'));
      } else {
        finishError(NordicDfuException('Opps!DFU Failed. Please try again!'));
      }
    });

    return completer.future;
  }

  static Future<void> _startAndroidNative({
    required String address,
    required String filePath,
    String? deviceName,
    bool isUpgradeDisconnected = false,
    void Function(String status)? onStatus,
    void Function(int percent)? onProgress,
  }) async {
    final completer = Completer<void>();
    StreamSubscription<dynamic>? sub;

    sub = _androidEvents.receiveBroadcastStream().listen((event) {
      if (event is! Map) {
        return;
      }
      final type = event['type'];
      if (type == 'status') {
        final status = (event['status'] ?? '').toString();
        if (status.isNotEmpty) onStatus?.call(status);
      } else if (type == 'progress') {
        final percent = event['percent'];
        if (percent is int) {
          onProgress?.call(percent);
        }
        final status = (event['status'] ?? '').toString();
        if (status.isNotEmpty) onStatus?.call(status);
      } else if (type == 'completed') {
        if (!completer.isCompleted) completer.complete();
      } else if (type == 'error') {
        final message = (event['message'] ?? 'Opps!DFU Failed. Please try again!').toString();
        if (!completer.isCompleted) completer.completeError(NordicDfuException(message));
      }
    }, onError: (Object e) {
      if (!completer.isCompleted) completer.completeError(e);
    });

    onStatus?.call('Waiting...');
    try {
      await _androidChannel.invokeMethod<void>('start', {
        'address': address,
        'filePath': filePath,
        if (deviceName != null && deviceName.isNotEmpty) 'deviceName': deviceName,
        'isUpgradeDisconnected': isUpgradeDisconnected,
      });
    } catch (e) {
      await sub.cancel();
      rethrow;
    }

    try {
      return await completer.future;
    } finally {
      await sub.cancel();
    }
  }
}
