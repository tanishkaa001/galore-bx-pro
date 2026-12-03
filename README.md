# MOKO BXP-Nordic Flutter

A Flutter-based mobile application for scanning, connecting to and configuring MOKO BXP-Nordic Bluetooth Low Energy (BLE) devices. The application supports advertisement parsing, device authentication, broadcast slot configuration, sensor data export, remote reminders and firmware updates.

The BLE communication protocol is implemented based on the official MOKO Nordic Android SDK.

## Features

- Real-time BLE device scanning
- Eddystone, BeaconX Pro and iBeacon advertisement parsing
- Password-protected device connection
- AES-based device authentication
- Six-slot broadcast configuration
- GATT characteristic read and write operations
- Device parameter configuration
- Battery and firmware information
- Sensor data monitoring and export
- Remote reminder functionality
- Nordic Device Firmware Update (DFU)
- Automatic connection retry handling
- Lazy loading of device configuration tabs
- Android and iOS support

## Application Modules

### BLE Device Scanning

Scans nearby Bluetooth devices and identifies supported BXP-Nordic advertisements. Device information is parsed and cached, with the scan interface refreshed every 500 milliseconds.

| Advertisement Type | Identifier | Supported Frames |
|---|---|---|
| Eddystone | FEAA | UID, URL, TLM |
| BeaconX Pro | FEAB / FEAC | INFO, iBeacon, 3-Axis, Temperature & Humidity |
| Apple iBeacon | 0x004C | iBeacon advertisement |
| OTA | EAFF | MK_OTA firmware update mode |

On iOS, the MAC address is extracted from advertisement service data, while the platform-specific device UUID is used for establishing BLE connections.

### Device Connection and Authentication

Handles BLE connections, service discovery and password verification.

- GATT connection with up to five retries
- MTU configuration of 247 bytes where supported
- Device lock state detection
- AES-based password authentication
- Platform-specific device identification

#### Connection Flow

    BLE Device Discovery
            |
            v
    Device Selection
            |
            v
    GATT Connection
            |
            v
    Lock State Verification
            |
            v
    Password Authentication
            |
            v
    Device Configuration

#### Device Lock States

| Lock State | Description |
|---|---|
| 0x00 | Locked; password required |
| 0x01 | Unlocked; password verification enabled |
| 0x02 | Password verification not required |

### Broadcast Slot Configuration

Supports configuration of six independent advertisement slots.

Each slot provides access to its broadcast frame type, advertisement interval, transmission power and advertisement data.

Slot configuration is performed through GATT characteristics using the corresponding slot channel.

### Device Settings

Provides access to configurable device parameters, including:

- Connectable status
- Device lock state
- Effective click interval
- Remote reminders
- Firmware updates
- Factory reset

### Device Information

Retrieves hardware and firmware information from the connected device.

- MAC address
- Manufacturer information
- Device model
- Firmware version
- Hardware information
- Battery voltage

### Sensor Data

Supports sensor advertisement parsing and data export for compatible BXP-Nordic devices, including 3-axis accelerometer and temperature and humidity data.

## BLE Communication Protocol

The application communicates with BXP-Nordic devices through two channels:

- **GATT Characteristics:** Direct reading and writing of device configuration parameters.
- **Parameter Channel:** Custom command communication through characteristic `E62A0002`.

### Parameter Frame Format

    Read:      EA [key] 00 00
    Write:     EA [key] [len_hi] [len_lo] [data...]
    Response:  EB [key] [len_hi] [len_lo] [data...]

Parameter keys and protocol encoding are maintained within the BLE communication layer.

### GATT Characteristics

| Characteristic UUID | Description |
|---|---|
| E62A0002 | Parameter communication channel |
| E62A0004 | Device type |
| E62A0005 | Broadcast slot types |
| E62A0006 | Battery voltage |
| A3C87502 | Slot channel selection |
| A3C87503 | Advertisement interval |
| A3C87504 | Radio TX power |
| A3C87505 | Advertisement TX power |
| A3C87506 | Device lock state |
| A3C87507 | Device unlock |
| A3C8750A | Slot advertisement data |
| A3C8750B | Factory reset |
| A3C8750C | Connectable status |

The complete parameter key definitions are available in `lib/ble/nordic_params_key.dart`.

## Firmware Update (DFU)

Supports Nordic Device Firmware Update using firmware ZIP packages.

The DFU module handles firmware selection, device connection, update progress, retry handling and completion status.

### DFU Workflow

    Select Firmware ZIP
            |
            v
    Initialize DFU
            |
            v
    Establish Device Connection
            |
            v
    Transfer Firmware
            |
            v
    Update Progress
            |
            v
    Scan and Reconnect

### Platform Implementation

| Platform | DFU Implementation | Device Identifier |
|---|---|---|
| Android | MKBleLib with native MethodChannel | MAC address |
| iOS | nordic_dfu | BLE device UUID |

Automatic retry handling is implemented for supported firmware variants that disconnect and advertise in `MK_OTA` mode during the update process.

- BXP-DH01
- BXP-DH_W7
- BXP-D04

The application retries after a three-second delay and aborts if the retry limit is exceeded.

## Device Detail Interface

The device configuration interface is divided into three tabs.

| Tab | Functionality | Loading |
|---|---|---|
| SLOT | Broadcast slot configuration | On page entry |
| SETTING | Device parameters and firmware update | On first selection |
| DEVICE | Hardware, firmware and battery information | On first selection |

Lazy loading is used to reduce unnecessary BLE read operations when opening the device details page.

## System Architecture

    Flutter User Interface
            |
            v
    ViewModel / Device Session
            |
            v
    BLE Communication Layer
            |
            ├── Advertisement Parser
            ├── Protocol Codec
            ├── Parameter Commands
            ├── GATT Read / Write
            └── Device Authentication
            |
            v
    MOKO BXP-Nordic Device

    Firmware Update Module
            |
            ├── Android: MKBleLib
            └── iOS: nordic_dfu

## Tech Stack

| Technology | Purpose |
|---|---|
| Flutter | Mobile application development |
| Dart | Programming language |
| flutter_blue_plus | BLE scanning and GATT communication |
| nordic_dfu | iOS firmware updates |
| MKBleLib | Android firmware updates |
| MethodChannel | Flutter-native Android communication |
| encrypt | AES password authentication |
| permission_handler | Runtime permission management |
| geolocator | Location service handling |
| file_picker | Firmware file selection |
| Android / iOS | Target platforms |

## Project Structure

    lib/
    ├── main.dart
    ├── ble/
    │   ├── nordic_ble_client.dart
    │   ├── nordic_device_session.dart
    │   ├── nordic_protocol_codec.dart
    │   ├── nordic_params_key.dart
    │   ├── nordic_constants.dart
    │   └── beaconx_parser.dart
    ├── dfu/
    │   ├── nordic_dfu_service.dart
    │   └── nordic_dfu_utils.dart
    ├── models/
    │   └── beaconx_info.dart
    ├── viewmodels/
    │   └── ble_scan_view_model.dart
    └── ui/
        ├── pages/
        │   ├── ble_scan_page.dart
        │   ├── device_detail_page.dart
        │   └── device_detail/
        └── widgets/

    android/
    ios/
    pubspec.yaml
    README.md

### Core Implementation

| File | Description |
|---|---|
| nordic_ble_client.dart | Low-level BLE and GATT communication |
| nordic_device_session.dart | Device connection and session management |
| nordic_protocol_codec.dart | Command encoding and response decoding |
| nordic_params_key.dart | Device parameter command definitions |
| nordic_constants.dart | BLE UUIDs and protocol constants |
| beaconx_parser.dart | BLE advertisement parsing |
| nordic_dfu_service.dart | Firmware update management |
| nordic_dfu_utils.dart | DFU device identification utilities |
| beaconx_info.dart | Beacon data model |
| ble_scan_view_model.dart | Device scanning and UI state management |

## Getting Started

### Prerequisites

- Flutter SDK
- Dart SDK
- Android SDK with minimum SDK level 26
- Xcode and CocoaPods for iOS development
- Physical Android or iOS device with BLE support
- Compatible MOKO BXP-Nordic device

### Installation

Install the project dependencies:

    flutter pub get

For iOS, install the CocoaPods dependencies:

    cd ios
    pod install
    cd ..

Connect a physical mobile device and run:

    flutter run

### Permissions

| Platform | Required Configuration |
|---|---|
| Android 12+ | Bluetooth Scan, Bluetooth Connect and applicable location permissions |
| Android 6–11 | Location permission for BLE scanning |
| iOS | NSBluetoothAlwaysUsageDescription |

### Android Build

Generate a release APK:

    flutter build apk --release

### iOS Build

    flutter build ios --release

## Applications

- Industrial IoT device configuration
- BLE beacon management
- Wireless sensor monitoring
- Asset tracking device configuration
- Indoor positioning systems
- Remote device management
- Embedded firmware maintenance

## References

- [MOKO Nordic Android SDK](https://github.com/BeaconX-Pro/01-Android-Nordic-SDK)
- [Flutter Blue Plus](https://pub.dev/packages/flutter_blue_plus)
- [Nordic DFU](https://pub.dev/packages/nordic_dfu)
- [Flutter Documentation](https://docs.flutter.dev/)

Android firmware updates use the MKBleLib dependency `1.0.0-beacon`, configured in `android/app/build.gradle.kts`.