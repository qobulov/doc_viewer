import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart'
    show AESEngine, BlockCipher, CBCBlockCipher, KeyParameter, ParametersWithIV;
import 'package:xml/xml.dart';

import 'office_package.dart';
import 'old/compound_file.dart';

/// Whether a DOCX, XLSX or PPTX file is locked with a password. It is then a
/// container of the old kind with the real file inside.
Future<bool> isProtectedOffice(String path) async {
  final file = await File(path).open();
  try {
    final start = await file.read(8);
    if (start.length < 8 || start.u32(0) != 0xE011CFD0) return false;
  } finally {
    await file.close();
  }
  return Isolate.run(() async {
    try {
      return CompoundFile(await File(path).readAsBytes())
              .stream('EncryptedPackage') !=
          null;
    } on Object {
      return false; // The viewer tells that it is damaged.
    }
  });
}

/// Writes the unlocked document to [target]; false when the password is wrong.
Future<bool> unlockOffice(String path, String target, String password) =>
    Isolate.run(() async {
      final file = CompoundFile(await File(path).readAsBytes());
      final info = file.stream('EncryptionInfo');
      final package = file.stream('EncryptedPackage');
      if (info == null || package == null) {
        throw const DamagedOfficeFileException('There is no document inside');
      }
      final words = Uint8List(password.length * 2);
      for (final (index, unit) in password.codeUnits.indexed) {
        ByteData.sublistView(words).setUint16(index * 2, unit, Endian.little);
      }
      final document = info.u16(0) == 4 && info.u16(2) == 4
          ? _unlockAgile(info.part(8, info.length - 8), package, words)
          : info.u16(2) == 2
          ? _unlockStandard(info, package, words)
          : throw const DamagedOfficeFileException('An unknown protection');
      if (document == null) return false;
      await File(target).writeAsBytes(document);
      return true;
    });

Uint8List _number(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);

Uint8List _joined(List<Uint8List> parts) =>
    (BytesBuilder(copy: false)..addAll(parts)).takeBytes();

extension on Hash {
  Uint8List of(List<Uint8List> parts) =>
      Uint8List.fromList(convert(_joined(parts)).bytes);
}

extension on BytesBuilder {
  void addAll(List<Uint8List> parts) => parts.forEach(add);
}

bool _isSame(Uint8List a, Uint8List b) {
  final length = min(a.length, b.length);
  for (var i = 0; i < length; i++) {
    if (a[i] != b[i]) return false;
  }
  return length > 0;
}

/// Makes guessing slow: the hash is taken many thousand times.
Uint8List _slowHash(Hash hash, Uint8List salt, Uint8List words, int rounds) {
  final first = hash.of([salt, words]);
  final buffer = Uint8List(4 + first.length)..setAll(4, first);
  final numbers = ByteData.sublistView(buffer);
  for (var i = 0; i < rounds; i++) {
    numbers.setUint32(0, i, Endian.little);
    buffer.setAll(4, hash.convert(buffer).bytes);
  }
  return buffer.sublist(4);
}

Uint8List _decrypt(BlockCipher cipher, Uint8List data) {
  final size = cipher.blockSize;
  final result = Uint8List(data.length ~/ size * size);
  for (var at = 0; at < result.length; at += size) {
    cipher.processBlock(data, at, result, at);
  }
  return result;
}

Uint8List _decryptCbc(Uint8List key, Uint8List start, Uint8List data) =>
    _decrypt(
      CBCBlockCipher(AESEngine())
        ..init(false, ParametersWithIV(KeyParameter(key), start)),
      data,
    );

// --- Office 2010 and later ---

Hash _hashNamed(String? name) => switch (name) {
  'SHA1' => sha1,
  'SHA256' => sha256,
  'SHA384' => sha384,
  'SHA512' => sha512,
  _ => throw const DamagedOfficeFileException('An unknown hash'),
};

/// The hash cut or filled up to the size of a key.
Uint8List _sized(Uint8List hash, int length) => Uint8List(length)
  ..fillRange(0, length, 0x36)
  ..setAll(0, hash.take(length));

Uint8List? _unlockAgile(Uint8List info, Uint8List package, Uint8List words) {
  final root = XmlDocument.parse(utf8.decode(info)).rootElement;
  final data = root.child('keyData')!;
  final lock = root.descendantsNamed('encryptedKey').first;
  Uint8List value(XmlElement from, String name) =>
      base64.decode(from.attribute(name)!);

  final hash = _hashNamed(lock.attribute('hashAlgorithm'));
  final salt = value(lock, 'saltValue');
  final secret = _slowHash(hash, salt, words, lock.number('spinCount')!);
  final keyLength = lock.number('keyBits')! ~/ 8;
  Uint8List open(String name, List<int> purpose) => _decryptCbc(
    _sized(hash.of([secret, Uint8List.fromList(purpose)]), keyLength),
    salt,
    value(lock, name),
  );

  final proof = open('encryptedVerifierHashInput', const [
    0xFE, 0xA7, 0xD2, 0x76, 0x3B, 0x4B, 0x9E, 0x79, //
  ]).sublist(0, lock.number('saltSize'));
  final expected = open('encryptedVerifierHashValue', const [
    0xD7, 0xAA, 0x0F, 0x6D, 0x30, 0x61, 0x34, 0x4E, //
  ]);
  if (!_isSame(hash.of([proof]), expected)) return null;
  final key = open('encryptedKeyValue', const [
    0x14, 0x6E, 0x0B, 0xE7, 0xAB, 0xAC, 0xD0, 0xD6, //
  ]).sublist(0, keyLength);

  final dataHash = _hashNamed(data.attribute('hashAlgorithm'));
  final dataSalt = value(data, 'saltValue');
  final blockSize = data.number('blockSize')!;
  final result = BytesBuilder(copy: false);
  for (var at = 8, part = 0; at < package.length; at += 4096, part++) {
    final start = _sized(dataHash.of([dataSalt, _number(part)]), blockSize);
    final length = min(4096, package.length - at);
    result.add(_decryptCbc(key, start, package.part(at, length)));
  }
  return _cut(result.takeBytes(), package);
}

/// The size of the document stands before it.
Uint8List _cut(Uint8List document, Uint8List package) =>
    document.sublist(0, min(package.u32(0), document.length));

// --- Office 2007 ---

Uint8List? _unlockStandard(Uint8List info, Uint8List package, Uint8List words) {
  final header = 12;
  final keyLength = info.u32(header + 16) ~/ 8;
  final verifier = header + info.u32(8);
  const hash = sha1;
  final salt = info.sublist(verifier + 4, verifier + 20);
  final secret = _slowHash(hash, salt, words, 50000);
  final last = hash.of([secret, _number(0)]);
  Uint8List half(int filler) => hash.of([
    Uint8List(64)
      ..fillRange(0, 64, filler)
      ..setAll(0, [for (final byte in last) byte ^ filler]),
  ]);
  final key = _joined([half(0x36), half(0x5C)]).sublist(0, keyLength);
  Uint8List open(Uint8List data) =>
      _decrypt(AESEngine()..init(false, KeyParameter(key)), data);

  final proof = open(info.sublist(verifier + 20, verifier + 36));
  final expected = open(info.sublist(verifier + 40, verifier + 72));
  if (!_isSame(hash.of([proof]), expected.sublist(0, 20))) return null;
  return _cut(open(package.sublist(8)), package);
}
