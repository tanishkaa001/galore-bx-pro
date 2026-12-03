import 'package:flutter/material.dart';

import '../../../../ble/nordic.dart';
import '../../../../models/slot_data.dart';
import '../../widgets/ble_loading_overlay.dart';
import '../../widgets/device_detail/bottom_picker_dialog.dart';
import '../../widgets/device_detail/settings_widgets.dart';

class SlotDetailPage extends StatefulWidget {
  const SlotDetailPage({
    super.key,
    required this.session,
    required this.slotIndex,
    required this.initialFrameType,
  });

  final NordicDeviceSession session;
  final int slotIndex;
  final SlotFrameType initialFrameType;

  @override
  State<SlotDetailPage> createState() => _SlotDetailPageState();
}

class _SlotDetailPageState extends State<SlotDetailPage> {
  late NordicOrderApi _api;
  SlotData? _data;
  List<SlotFrameType> _frameTypes = [];
  var _triggerEnabled = false;
  var _triggerTypeIndex = 0;
  List<NordicTriggerType> _triggerOptions = [];
  var _triggerParams = TriggerParams();
  final _durationController = TextEditingController();

  final _namespaceController = TextEditingController();
  final _instanceController = TextEditingController();
  final _urlController = TextEditingController();
  final _deviceNameController = TextEditingController();
  final _uuidController = TextEditingController();
  final _majorController = TextEditingController();
  final _minorController = TextEditingController();
  final _intervalController = TextEditingController();
  var _urlSchemeIndex = 0;
  var _txPowerIndex = 6;
  var _advTxPower = 0.0;

  @override
  void initState() {
    super.initState();
    _api = NordicOrderApi(widget.session.client);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await runWithBleLoading(context, () async {
      final slot = NordicSlot.values[widget.slotIndex];
      _frameTypes = await _api.availableFrameTypes(widget.session.deviceInfo.deviceType);
      _buildTriggerOptions();
      _data = await _api.loadSlotDetail(slot: slot, frameType: widget.initialFrameType);
      _applyToControllers(_data!);
      if (mounted) setState(() {});
    });
  }

  void _buildTriggerOptions() {
    final type = widget.session.deviceInfo.deviceType;
    _triggerOptions = [NordicTriggerType.none];
    if ((type & 2) != 0) {
      _triggerOptions.addAll([NordicTriggerType.temperature, NordicTriggerType.humidity]);
    }
    if ((type & 1) != 0) {
      _triggerOptions.add(NordicTriggerType.move);
    }
    _triggerOptions.addAll([
      if (!widget.session.deviceInfo.noSingleTrigger) NordicTriggerType.tapSingle,
      NordicTriggerType.tapDouble,
      NordicTriggerType.tapTriple,
    ]);
    if ((type & 4) != 0) {
      _triggerOptions.add(NordicTriggerType.light);
    }
    if (widget.session.deviceInfo.supportTamperDetect) {
      _triggerOptions.add(NordicTriggerType.tamper);
    }
  }

  void _applyToControllers(SlotData data) {
    _namespaceController.text = data.namespace;
    _instanceController.text = data.instanceId;
    _urlController.text = data.frameType == SlotFrameType.url
        ? decodeUrlContentHex(data.urlContent)
        : _hexToAscii(data.urlContent);
    _deviceNameController.text = data.deviceName;
    _uuidController.text = data.iBeaconUuid;
    _majorController.text = int.tryParse(data.major, radix: 16)?.toString() ?? data.major;
    _minorController.text = int.tryParse(data.minor, radix: 16)?.toString() ?? data.minor;
    _intervalController.text = data.advIntervalDisplay.toString();
    _txPowerIndex = NordicTxPower.ordinalFromTxPower(data.txPower);
    _advTxPower = (data.isIBeacon ? data.rssi1m : data.rssi0m).toDouble();
    _urlSchemeIndex = NordicUrlScheme.schemes.indexWhere((s) => s.code == data.urlSchemeCode);
    if (_urlSchemeIndex < 0) _urlSchemeIndex = 0;
    _triggerEnabled = data.triggerType != NordicTriggerType.none;
    _triggerTypeIndex = _triggerOptions.indexOf(data.triggerType);
    if (_triggerTypeIndex < 0) _triggerTypeIndex = 0;
    _triggerParams = TriggerParams.fromSlotTrigger(data.triggerType, data.triggerDataHex);
    _durationController.text = _triggerParams.duration.toString();
  }

  String _hexToAscii(String hex) {
    if (hex.isEmpty) return '';
    try {
      return String.fromCharCodes(hexToBytes(hex));
    } catch (_) {
      return hex;
    }
  }

  Future<void> _save() async {
    final data = _data;
    if (data == null) return;
    if (!_validate(data)) return;

    await runWithBleLoading(context, () async {
      await _api.saveSlotDetail(data);
      if (_triggerEnabled && _triggerOptions[_triggerTypeIndex] != NordicTriggerType.none) {
        await _saveTrigger();
      } else {
        await widget.session.client.writeTriggerFrame(NordicTriggerCodec.buildClose());
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved successfully')),
      );
      Navigator.of(context).pop(true);
    });
  }

  Future<void> _saveTrigger() async {
    final type = _triggerOptions[_triggerTypeIndex];
    if (!_validateTrigger(type)) {
      return;
    }
    final frame = _triggerParams.buildFrame(type);
    await widget.session.client.writeTriggerFrame(frame);
  }

  bool _validateTrigger(NordicTriggerType type) {
    final needsDuration = switch (type) {
      NordicTriggerType.move ||
      NordicTriggerType.tapSingle ||
      NordicTriggerType.tapDouble ||
      NordicTriggerType.tapTriple ||
      NordicTriggerType.tamper => true,
      NordicTriggerType.light => !_triggerParams.isAlwaysAdv,
      _ => false,
    };
    if (needsDuration) {
      final duration = int.tryParse(_durationController.text.trim());
      if (duration == null || duration < 1 || duration > 65535) {
        _toast('Advertising duration range is 1~65535');
        return false;
      }
      _triggerParams.duration = duration;
    }
    return true;
  }

  bool _validate(SlotData data) {
    final interval = int.tryParse(_intervalController.text.trim());
    if (interval == null || interval < 1 || interval > 100) {
      _toast('Adv interval range is 1~100');
      return false;
    }
    data.advInterval = interval * 100;
    data.txPower = NordicTxPower.fromOrdinal(_txPowerIndex);
    if (data.isIBeacon) {
      data.rssi1m = _advTxPower.round();
    } else {
      data.rssi0m = _advTxPower.round();
    }

    switch (data.frameType) {
      case SlotFrameType.uid:
        data.namespace = _namespaceController.text.trim().toUpperCase();
        data.instanceId = _instanceController.text.trim().toUpperCase();
        if (data.namespace.length != 20 || data.instanceId.length != 12) {
          _toast('UID format incorrect');
          return false;
        }
      case SlotFrameType.url:
        data.urlSchemeCode = NordicUrlScheme.schemes[_urlSchemeIndex].code;
        data.urlContent = encodeUrlContentToHex(_urlController.text);
        if (data.urlContent.isEmpty) {
          _toast('URL cannot be empty');
          return false;
        }
      case SlotFrameType.device:
        data.deviceName = _deviceNameController.text.trim();
        if (data.deviceName.isEmpty || data.deviceName.length > 20) {
          _toast('Device name must be 1~20 characters');
          return false;
        }
      case SlotFrameType.ibeacon:
        data.iBeaconUuid = _uuidController.text.trim().toUpperCase();
        final major = int.tryParse(_majorController.text.trim()) ?? 0;
        final minor = int.tryParse(_minorController.text.trim()) ?? 0;
        data.major = major.toRadixString(16).padLeft(4, '0');
        data.minor = minor.toRadixString(16).padLeft(4, '0');
        if (data.iBeaconUuid.length != 32) {
          _toast('UUID must be 32 hex characters');
          return false;
        }
      default:
        break;
    }
    return true;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickFrameType() async {
    final labels = _frameTypes.map((t) => t.label).toList();
    final current = _frameTypes.indexOf(_data!.frameType);
    final picked = await showBottomPicker(
      context: context,
      options: labels,
      selectedIndex: current >= 0 ? current : 0,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _data = _data!.copyWith(frameType: _frameTypes[picked]);
    });
  }

  @override
  void dispose() {
    _namespaceController.dispose();
    _instanceController.dispose();
    _urlController.dispose();
    _deviceNameController.dispose();
    _uuidController.dispose();
    _majorController.dispose();
    _minorController.dispose();
    _intervalController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return const DetailScaffold(title: 'Slot', body: SizedBox.shrink());
    }

    return DetailScaffold(
      title: 'SLOT ${widget.slotIndex + 1}',
      showSave: true,
      onSave: _save,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SettingsCard(
            child: SettingsNavRow(
              title: 'Frame Type',
              trailing: data.frameType.label,
              onTap: _pickFrameType,
            ),
          ),
          SettingsCard(child: _buildFrameFields(data)),
          if (data.frameType != SlotFrameType.noData) ...[
            SettingsCard(
              child: Column(
                children: [
                  SettingsSwitchRow(
                    label: 'Trigger',
                    value: _triggerEnabled,
                    onChanged: (v) => setState(() => _triggerEnabled = v),
                  ),
                  if (_triggerEnabled) ...[
                    SettingsNavRow(
                      title: 'Trigger Type',
                      trailing: _triggerOptions[_triggerTypeIndex].label,
                      onTap: () async {
                        final picked = await showBottomPicker(
                          context: context,
                          options: _triggerOptions.map((e) => e.label).toList(),
                          selectedIndex: _triggerTypeIndex,
                        );
                        if (picked != null && mounted) {
                          setState(() => _triggerTypeIndex = picked);
                        }
                      },
                    ),
                    const SettingsDivider(),
                    ..._buildTriggerFields(_triggerOptions[_triggerTypeIndex]),
                  ],
                ],
              ),
            ),
            SettingsCard(
              child: Column(
                children: [
                  SettingsLabelRow(
                    label: 'Adv Interval',
                    child: SettingsTextField(
                      controller: _intervalController,
                      suffix: '×100ms',
                      width: 80,
                    ),
                  ),
                  const SettingsDivider(),
                  SettingsSliderRow(
                    label: 'Tx Power',
                    value: _txPowerIndex.toDouble(),
                    min: 0,
                    max: 8,
                    suffix: NordicTxPower.label(NordicTxPower.fromOrdinal(_txPowerIndex)),
                    onChanged: (v) => setState(() => _txPowerIndex = v.round()),
                  ),
                  if (data.frameType != SlotFrameType.tlm) ...[
                    const SettingsDivider(),
                    SettingsSliderRow(
                      label: data.isIBeacon ? 'RSSI@1m' : 'RSSI@0m',
                      value: _advTxPower,
                      min: -100,
                      max: 0,
                      suffix: '${_advTxPower.round()}dBm',
                      onChanged: (v) => setState(() => _advTxPower = v),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFrameFields(SlotData data) {
    switch (data.frameType) {
      case SlotFrameType.uid:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Namespace (20 hex)'),
            SettingsHexField(controller: _namespaceController, maxLength: 20),
            const SizedBox(height: 8),
            const Text('Instance ID (12 hex)'),
            SettingsHexField(controller: _instanceController, maxLength: 12),
          ],
        );
      case SlotFrameType.url:
        return Column(
          children: [
            SettingsNavRow(
              title: 'URL Scheme',
              trailing: NordicUrlScheme.schemes[_urlSchemeIndex].prefix,
              onTap: () async {
                final picked = await showBottomPicker(
                  context: context,
                  options: NordicUrlScheme.schemes.map((s) => s.prefix).toList(),
                  selectedIndex: _urlSchemeIndex,
                );
                if (picked != null && mounted) setState(() => _urlSchemeIndex = picked);
              },
            ),
            const SettingsDivider(),
            TextField(
              controller: _urlController,
              decoration: const InputDecoration(labelText: 'URL content'),
            ),
          ],
        );
      case SlotFrameType.device:
        return TextField(
          controller: _deviceNameController,
          decoration: const InputDecoration(labelText: 'Device Name'),
        );
      case SlotFrameType.ibeacon:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('UUID (32 hex)'),
            SettingsHexField(controller: _uuidController, maxLength: 32),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _majorController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Major'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _minorController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Minor'),
                  ),
                ),
              ],
            ),
          ],
        );
      default:
        return Text(
          'No additional fields for ${data.frameType.label}',
          style: const TextStyle(color: Colors.grey),
        );
    }
  }

  List<Widget> _buildTriggerFields(NordicTriggerType type) {
    switch (type) {
      case NordicTriggerType.temperature:
        return [
          SettingsNavRow(
            title: 'Condition',
            trailing: _triggerParams.isAbove ? 'Above' : 'Below',
            onTap: () => setState(() => _triggerParams.isAbove = !_triggerParams.isAbove),
          ),
          SettingsSliderRow(
            label: 'Temperature',
            value: _triggerParams.tempSliderValue.toDouble(),
            min: 0,
            max: 120,
            suffix: _triggerParams.tempDisplay,
            onChanged: (v) => setState(() => _triggerParams.tempSliderValue = v.round()),
          ),
          _buildAdvModeFields(),
        ];
      case NordicTriggerType.humidity:
        return [
          SettingsNavRow(
            title: 'Condition',
            trailing: _triggerParams.isAbove ? 'Above' : 'Below',
            onTap: () => setState(() => _triggerParams.isAbove = !_triggerParams.isAbove),
          ),
          SettingsSliderRow(
            label: 'Humidity',
            value: _triggerParams.humiditySliderValue.toDouble(),
            min: 0,
            max: 100,
            suffix: _triggerParams.humidityDisplay,
            onChanged: (v) => setState(() => _triggerParams.humiditySliderValue = v.round()),
          ),
          _buildAdvModeFields(),
        ];
      case NordicTriggerType.light:
        return [
          SettingsSwitchRow(
            label: 'Always Advertising',
            value: _triggerParams.isAlwaysAdv,
            onChanged: (v) => setState(() => _triggerParams.isAlwaysAdv = v),
          ),
          if (!_triggerParams.isAlwaysAdv) _buildDurationField(),
          _buildAdvModeFields(),
        ];
      case NordicTriggerType.move:
      case NordicTriggerType.tapSingle:
      case NordicTriggerType.tapDouble:
      case NordicTriggerType.tapTriple:
      case NordicTriggerType.tamper:
        return [
          _buildDurationField(),
          _buildAdvModeFields(),
        ];
      case NordicTriggerType.none:
        return const [];
    }
  }

  Widget _buildDurationField() {
    return SettingsLabelRow(
      label: 'Duration (s)',
      child: SettingsTextField(controller: _durationController, width: 100),
    );
  }

  Widget _buildAdvModeFields() {
    return SettingsNavRow(
      title: 'Advertising',
      trailing: _triggerParams.isStart ? 'Start' : 'Stop',
      onTap: () => setState(() => _triggerParams.isStart = !_triggerParams.isStart),
    );
  }
}
