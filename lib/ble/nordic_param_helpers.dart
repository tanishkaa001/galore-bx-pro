String hexString(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString().toUpperCase();
}

List<int> hexToBytes(String hex) {
  final normalized = hex.replaceAll(':', '').replaceAll(' ', '');
  final bytes = <int>[];
  for (var i = 0; i < normalized.length; i += 2) {
    bytes.add(int.parse(normalized.substring(i, i + 2), radix: 16));
  }
  return bytes;
}

int bytesToInt(List<int> bytes) {
  var value = 0;
  for (final byte in bytes) {
    value = (value << 8) | (byte & 0xFF);
  }
  return value;
}

String formatMacAddress(String mac) {
  final normalized = mac.replaceAll(':', '').toUpperCase();
  if (normalized.length != 12) {
    return mac;
  }
  final parts = <String>[];
  for (var i = 0; i < 12; i += 2) {
    parts.add(normalized.substring(i, i + 2));
  }
  return parts.join(':');
}

/// Parsed tail fields from a FEAB INFO (0x40) advertisement frame.
class FeabInfoMeta {
  const FeabInfoMeta({this.mac, this.firmwareVersionHex});

  final String? mac;
  final String? firmwareVersionHex;
}

/// FEAB INFO (0x40): last 8 bytes = 6-byte MAC + 2-byte firmware version.
FeabInfoMeta? parseFeabInfoMeta(List<int> bytes) {
  if (bytes.isEmpty || (bytes[0] & 0xFF) != 0x40 || bytes.length < 8) {
    return null;
  }
  return FeabInfoMeta(
    mac: formatMacAddress(hexString(bytes.sublist(bytes.length - 8, bytes.length - 2))),
    firmwareVersionHex: hexString(bytes.sublist(bytes.length - 2)),
  );
}

/// FEAB non-INFO frames embed the device MAC in the last 6 bytes.
String? macFromFeabServiceData(List<int> bytes) {
  if (bytes.isEmpty) {
    return null;
  }
  if ((bytes[0] & 0xFF) == 0x40) {
    return parseFeabInfoMeta(bytes)?.mac;
  }
  if (bytes.length < 6) {
    return null;
  }
  return formatMacAddress(hexString(bytes.sublist(bytes.length - 6)));
}

String bytesToAscii(List<int> bytes) {
  return String.fromCharCodes(bytes.where((b) => b != 0)).trim();
}

const _urlExpansionMap = <int, String>{
  0x00: '.com/',
  0x01: '.org/',
  0x02: '.edu/',
  0x03: '.net/',
  0x04: '.info/',
  0x05: '.biz/',
  0x06: '.gov/',
  0x07: '.com',
  0x08: '.org',
  0x09: '.edu',
  0x0A: '.net',
  0x0B: '.info',
  0x0C: '.biz',
  0x0D: '.gov',
};

/// Decode URL content hex using native UrlExpansionEnum rules:
/// if the last byte is an expansion code, append its string.
String decodeUrlContentHex(String hex) {
  if (hex.isEmpty) return '';
  try {
    final bytes = hexToBytes(hex);
    if (bytes.isEmpty) return '';
    final last = bytes.last & 0xFF;
    final expansion = _urlExpansionMap[last];
    if (expansion == null) {
      return String.fromCharCodes(bytes);
    }
    return String.fromCharCodes(bytes.sublist(0, bytes.length - 1)) + expansion;
  } catch (_) {
    return hex;
  }
}

/// Encode URL content string into hex using native UrlExpansionEnum rules:
/// if ends with known expansion string, store it as a final expansion byte.
String encodeUrlContentToHex(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return '';
  for (final entry in _urlExpansionMap.entries) {
    final suffix = entry.value;
    if (trimmed.endsWith(suffix) && trimmed.length > suffix.length) {
      final core = trimmed.substring(0, trimmed.length - suffix.length);
      final coreHex = core.codeUnits
          .map((c) => c.toRadixString(16).padLeft(2, '0'))
          .join()
          .toUpperCase();
      final suffixHex = entry.key.toRadixString(16).padLeft(2, '0').toUpperCase();
      return coreHex + suffixHex;
    }
  }
  return trimmed.codeUnits
      .map((c) => c.toRadixString(16).padLeft(2, '0'))
      .join()
      .toUpperCase();
}

List<int> passwordToBytes(String password) {
  final bytes = List<int>.filled(16, 0xFF);
  final source = password.codeUnits;
  for (var i = 0; i < source.length && i < 16; i++) {
    bytes[i] = source[i];
  }
  return bytes;
}
