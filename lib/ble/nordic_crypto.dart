import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

List<int> nordicAesEncrypt(List<int> value, List<int> password) {
  final key = Key(Uint8List.fromList(password));
  final encrypter = Encrypter(AES(key, mode: AESMode.ecb, padding: null));
  final encrypted = encrypter.encryptBytes(value, iv: IV.fromLength(16));
  return encrypted.bytes.sublist(0, 16);
}
