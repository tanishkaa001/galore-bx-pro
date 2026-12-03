import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../ble/nordic.dart';
import '../models/beaconx_info.dart';

class BleScanViewModel extends ChangeNotifier {
  static const titleBarColor = Color(0xFF2F84D0);

  final Map<String, BeaconXInfo> _devices = {};
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  Timer? _scanTimer;
  Timer? _uiRefreshTimer;

  bool _isScanning = false;
  bool _retryScanOnResume = false;
  String? _lastError;

  String _filterKeyword = '';
  int _filterRssiDbm = -100;

  bool _disposed = false;

  NordicDeviceSession? _connectedSession;

  NordicDeviceSession? get connectedSession => _connectedSession;

  bool get isScanning => _isScanning;
  String? get lastError => _lastError;

  String get filterKeyword => _filterKeyword;
  int get filterRssiDbm => _filterRssiDbm;

  bool get hasFilter =>
      _filterKeyword.trim().isNotEmpty || _filterRssiDbm != -100;

  List<BeaconXInfo> get filteredDevices {
    final list = _devices.values.where(matchesFilter).toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return list;
  }

  Future<void> init(BuildContext context) async {
    await startScan(context: context, clearDevices: true);
  }

  @override
  void dispose() {
    _disposed = true;
    _scanTimer?.cancel();
    _scanTimer = null;
    _stopUiRefreshTimer();
    stopScan();
    unawaited(_connectedSession?.disconnect());
    _connectedSession = null;
    super.dispose();
  }

  void onAppResumed(BuildContext context) {
    if (_retryScanOnResume && !_isScanning) {
      _retryScanOnResume = false;
      unawaited(startScan(context: context, clearDevices: false));
    }
  }

  String filterSummary() {
    final keyword = _filterKeyword.trim();
    final buffer = StringBuffer();
    if (keyword.isNotEmpty) {
      buffer.write(keyword);
      buffer.write(';');
    }
    if (_filterRssiDbm != -100) {
      buffer.write('$_filterRssiDbm');
      buffer.write('dBm;');
    }
    return buffer.toString();
  }

  bool matchesFilter(BeaconXInfo device) {
    if (device.rssi <= _filterRssiDbm) {
      return false;
    }

    final keyword = _filterKeyword.trim();
    if (keyword.isEmpty) {
      return true;
    }

    final keywordLower = keyword.toLowerCase();
    final name = device.name.isNotEmpty ? device.name : device.mac;
    if (name.toLowerCase().contains(keywordLower)) {
      return true;
    }

    final keywordForMac = keywordLower.replaceAll(':', '');
    final mac = device.mac.replaceAll(':', '').toLowerCase();
    return mac.contains(keywordForMac);
  }

  Future<void> applyFilter({
    required BuildContext context,
    required String keyword,
    required int rssiDbm,
  }) async {
    _filterKeyword = keyword.trim();
    _filterRssiDbm = rssiDbm;
    _safeNotify();

    if (hasFilter) {
      await clearListAndRescan(context);
    }
  }

  Future<void> clearFilterAndRescan(BuildContext context) async {
    _filterKeyword = '';
    _filterRssiDbm = -100;
    await startScan(context: context, clearDevices: true);
  }

  Future<void> clearListAndRescan(BuildContext context) async {
    await startScan(context: context, clearDevices: true);
  }

  Future<void> startScan({
    required BuildContext context,
    required bool clearDevices,
  }) async {
    _lastError = null;
    if (clearDevices) {
      _devices.clear();
      BeaconXParser.clearCache();
      _safeNotify();
    }
    _setIsScanning(true);
    _startUiRefreshTimer();

    final granted = await _requestPermissions(context);
    if (!granted) {
      _lastError = 'Please allow Bluetooth scan permission first.';
      _setIsScanning(false);
      return;
    }

    try {
      _scanTimer?.cancel();
      _scanTimer = Timer(const Duration(seconds: 60), () {
        if (_isScanning) {
          stopScan();
        }
      });

      await FlutterBluePlus.stopScan();
      await FlutterBluePlus.startScan(
        androidScanMode: AndroidScanMode.lowLatency,
        timeout: const Duration(seconds: 60),
      );

      _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.onScanResults.listen(
        (results) {
          for (final result in results) {
            final parsed = BeaconXParser.parse(result);
            if (parsed != null) {
              _devices[parsed.deviceId] = parsed;
            }
          }
        },
        onError: (error) {
          _lastError = error.toString();
          _setIsScanning(false);
        },
        onDone: () {
          _setIsScanning(false);
        },
      );
    } catch (error) {
      if (Platform.isIOS) {
        if (!context.mounted) {
          _lastError = error.toString();
          _setIsScanning(false);
          return;
        }
        await _ensureIosBluetoothReady(context: context, showDialog: true);
      }
      _scanTimer?.cancel();
      _scanTimer = null;
      _lastError = error.toString();
      _setIsScanning(false);
    }
  }

  void stopScan() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _stopUiRefreshTimer();
    _scanSubscription?.cancel();
    _scanSubscription = null;
    FlutterBluePlus.stopScan();
    _setIsScanning(false);
  }

  void _startUiRefreshTimer() {
    _uiRefreshTimer?.cancel();
    _uiRefreshTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!_isScanning || _disposed) {
        return;
      }
      _safeNotify();
    });
  }

  void _stopUiRefreshTimer() {
    _uiRefreshTimer?.cancel();
    _uiRefreshTimer = null;
  }

  Future<NordicDeviceSession> connectDevice({
    required BuildContext context,
    required BeaconXInfo device,
    String? password,
  }) async {
    stopScan();

    final granted = await _requestPermissions(context);
    if (!granted) {
      throw NordicProtocolException('Please allow Bluetooth connect permission first.');
    }

    await _connectedSession?.disconnect();
    final session = await NordicDeviceSession.connect(
      beaconInfo: device,
      password: password,
    );
    _connectedSession = session;
    _safeNotify();
    return session;
  }

  Future<void> onReturnedFromDetail(BuildContext context) async {
    await disconnectDevice();
    if (context.mounted) {
      await startScan(context: context, clearDevices: true);
    }
  }

  Future<void> disconnectDevice() async {
    await _connectedSession?.disconnect();
    _connectedSession = null;
    _safeNotify();
  }

  Future<bool> _requestPermissions(BuildContext context) async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final allGranted = statuses.values.every((status) => status.isGranted);
      if (!allGranted) {
        final anyPermanentlyDenied =
            statuses.values.any((status) => status.isPermanentlyDenied);
        if (!context.mounted) {
          return false;
        }
        await _showPermissionDialog(context, anyPermanentlyDenied);
        return false;
      }

      final locationServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!locationServiceEnabled) {
        await Geolocator.openLocationSettings();
        return false;
      }

      return true;
    }

    if (Platform.isIOS) {
      return _ensureIosBluetoothReady(context: context, showDialog: true);
    }

    return false;
  }

  Future<bool> _ensureIosBluetoothReady({
    required BuildContext context,
    required bool showDialog,
  }) async {
    final supported = await FlutterBluePlus.isSupported;
    if (!supported) {
      _lastError = 'Bluetooth is not supported on this device.';
      _safeNotify();
      return false;
    }

    BluetoothAdapterState state;
    try {
      state = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(
            const Duration(seconds: 12),
            onTimeout: () => BluetoothAdapterState.unknown,
          );
    } catch (_) {
      state = BluetoothAdapterState.unknown;
    }

    if (state == BluetoothAdapterState.on) {
      return true;
    }

    if (!showDialog) {
      return false;
    }

    if (state == BluetoothAdapterState.unauthorized) {
      if (!context.mounted) {
        return false;
      }
      await _showBluetoothPermissionDialog(context);
      return false;
    }

    if (state == BluetoothAdapterState.off) {
      if (!context.mounted) {
        return false;
      }
      await _showBluetoothOffDialog(context);
      return false;
    }

    _lastError = 'Bluetooth is currently unavailable: $state';
    _safeNotify();
    return false;
  }

  Future<void> _showBluetoothPermissionDialog(BuildContext context) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Bluetooth Permission Required'),
        content: const Text(
          'Please allow Bluetooth permission in the system dialog. '
          'If you previously selected "Don\'t Allow", enable Bluetooth for this app in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop(true);
              _retryScanOnResume = true;
              await openAppSettings();
            },
            child: const Text('Settings'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBluetoothOffDialog(BuildContext context) async {
    NavigatorState? dialogNavigator;
    final subscription = FlutterBluePlus.adapterState
        .where((s) => s == BluetoothAdapterState.on)
        .listen((_) {
      if (dialogNavigator != null && dialogNavigator!.canPop()) {
        dialogNavigator!.pop(true);
      }
    });

    final turnedOn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        dialogNavigator = Navigator.of(context);
        return AlertDialog(
          title: const Text('Turn On Bluetooth'),
          content: const Text('Bluetooth is turned off. Please turn it on to continue.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );

    await subscription.cancel();
    if (turnedOn == true && !_isScanning) {
      if (context.mounted) {
        unawaited(startScan(context: context, clearDevices: false));
      }
    }
  }

  Future<void> _showPermissionDialog(
    BuildContext context,
    bool permanentlyDenied,
  ) async {
    final shouldRetry = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Bluetooth Permission Required'),
        content: Text(
          permanentlyDenied
              ? 'Bluetooth permission has been permanently denied. Please enable it manually in Settings.'
              : 'This app needs Bluetooth permission to scan and connect to devices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Exit'),
          ),
          TextButton(
            onPressed: () async {
              if (permanentlyDenied) {
                Navigator.of(context).pop(false);
                _retryScanOnResume = true;
                await openAppSettings();
              } else {
                Navigator.of(context).pop(true);
                _retryScanOnResume = true;
                await openAppSettings();
              }
            },
            child: Text(permanentlyDenied ? 'Settings' : 'Retry'),
          ),
        ],
      ),
    );

    if (shouldRetry == true && !permanentlyDenied) {
      if (!context.mounted) {
        return;
      }
      await _requestPermissions(context);
    } else if (shouldRetry == false) {
      if (!Platform.isIOS) {
        if (!context.mounted) {
          return;
        }
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Bluetooth permission is required. The app will now exit.',
            ),
            duration: Duration(seconds: 2),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 800));
        SystemNavigator.pop();
      }
    }
  }

  void _setIsScanning(bool value) {
    if (_isScanning == value) {
      return;
    }
    _isScanning = value;
    if (!value) {
      _stopUiRefreshTimer();
    }
    _safeNotify();
  }

  void _safeNotify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }
}
