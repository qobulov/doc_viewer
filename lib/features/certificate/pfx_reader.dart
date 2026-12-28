import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'der.dart';

class Certificate {
  const Certificate({
    required this.owner,
    required this.issuer,
    required this.serial,
    required this.validFrom,
    required this.validTo,
  });

  /// Names and values in the order of the certificate.
  final List<({String name, String value})> owner;
  final List<({String name, String value})> issuer;
  final String serial;
  final DateTime? validFrom;
  final DateTime? validTo;

  static String? nameOf(List<({String name, String value})> person) {
    for (final name in const ['Name', 'Organization']) {
      for (final part in person) {
        if (part.name == name) return part.value;
      }
    }
    return person.firstOrNull?.value;
  }
}

typedef CertificateFile = ({List<Certificate> certificates, bool hasKey});

class WrongPasswordException implements Exception {}

/// Protected in a way that the app does not know.
class UnknownProtectionException implements Exception {}

/// Reads what a PFX or a CER file says about its owner. The private key is
/// neither decrypted nor kept.
Future<CertificateFile> readCertificates(String path, String password) =>
    Isolate.run(() {
      final bytes = File(path).readAsBytesSync();
      return bytes.isNotEmpty && bytes.first == Der.sequence
          ? _read(Der.parse(bytes), password)
          : _readPem(latin1.decode(bytes));
    });

CertificateFile _readPem(String text) {
  final blocks = RegExp(
    '-----BEGIN CERTIFICATE-----([^-]*)-----END CERTIFICATE-----',
  ).allMatches(text);
  if (blocks.isEmpty) throw const FormatException('No certificate');
  return (
    certificates: [
      for (final block in blocks)
        _certificate(
          Der.parse(base64.decode(block[1]!.replaceAll(RegExp(r'\s'), ''))),
        ),
    ],
    hasKey: text.contains('PRIVATE KEY-----'),
  );
}

CertificateFile _read(Der file, String password) {
  // A PFX begins with its version, a certificate with its content.
  if (file[0].tag != Der.integer) {
    return (certificates: [_certificate(file)], hasKey: false);
  }
  final certificates = <Certificate>[];
  var hasKey = false;
  for (final part in Der.parse(file[1][1][0].bytes).children) {
    for (final bag in _open(part, password).children) {
      switch (bag[0].id) {
        case '$_bags.1' || '$_bags.2':
          hasKey = true;
        case '$_bags.3':
          certificates.add(_certificate(Der.parse(bag[1][0][1][0].bytes)));
      }
    }
  }
  return (certificates: certificates, hasKey: hasKey);
}

const _bags = '1.2.840.113549.1.12.10.1';
const _encrypted = '1.2.840.113549.1.7.6';

Der _open(Der part, String password) {
  if (part[0].id != _encrypted) return Der.parse(part[1][0].bytes);
  final content = part[1][0][1];
  final Uint8List opened;
  try {
    opened = _decrypt(content[1], content[2].bytes, password);
  } on ArgumentError {
    // The padding at the end is wrong.
    throw WrongPasswordException();
  }
  try {
    return Der.parse(opened)..children;
  } on FormatException {
    // One of 256 wrong passwords leaves a padding that looks right.
    throw WrongPasswordException();
  }
}

Uint8List _decrypt(Der algorithm, Uint8List data, String password) {
  const old = '1.2.840.113549.1.12.1';
  final settings = algorithm[1];
  switch (algorithm[0].id) {
    case '$old.3':
      return _run(DESedeEngine(), _oldKey(settings, password, 24, 8), data);
    case '$old.4':
      return _run(DESedeEngine(), _oldKey(settings, password, 16, 8), data);
    case '$old.5' || '$old.6':
      final bits = algorithm[0].id.endsWith('5') ? 128 : 40;
      final key = _oldKey(settings, password, bits ~/ 8, 8);
      return _run(
        RC2Engine(),
        ParametersWithIV(
          RC2Parameters((key.parameters! as KeyParameter).key, bits: bits),
          key.iv,
        ),
        data,
      );
    case '1.2.840.113549.1.5.13':
      final cipher = settings[1];
      final size = switch (cipher[0].id) {
        '2.16.840.1.101.3.4.1.2' => 16,
        '2.16.840.1.101.3.4.1.22' => 24,
        '2.16.840.1.101.3.4.1.42' => 32,
        '1.2.840.113549.3.7' => 24,
        _ => throw UnknownProtectionException(),
      };
      return _run(
        cipher[0].id == '1.2.840.113549.3.7' ? DESedeEngine() : AESEngine(),
        ParametersWithIV(
          KeyParameter(_newKey(settings[0], password, size)),
          cipher[1].bytes,
        ),
        data,
      );
    default:
      throw UnknownProtectionException();
  }
}

ParametersWithIV _oldKey(Der settings, String password, int size, int ivSize) {
  // The password in letters of two bytes, with a zero at the end.
  final bytes = Uint8List.fromList([
    for (final unit in [...password.codeUnits, 0]) ...[unit >> 8, unit & 0xFF],
  ]);
  final generator = PKCS12ParametersGenerator(SHA1Digest())
    ..init(bytes, settings[0].bytes, _rounds(settings[1]));
  return generator.generateDerivedParametersWithIV(size, ivSize);
}

Uint8List _newKey(Der method, String password, int size) {
  final settings = method[1];
  if (method[0].id != '1.2.840.113549.1.5.12') {
    throw UnknownProtectionException();
  }
  final function = settings.children
      .where((part) => part.tag == Der.sequence)
      .firstOrNull;
  final digest = switch (function?[0].id) {
    null || '1.2.840.113549.2.7' => SHA1Digest(),
    '1.2.840.113549.2.9' => SHA256Digest(),
    '1.2.840.113549.2.10' => SHA384Digest(),
    '1.2.840.113549.2.11' => SHA512Digest(),
    _ => throw UnknownProtectionException(),
  };
  final derivator = PBKDF2KeyDerivator(HMac(digest, digest.byteLength))
    ..init(Pbkdf2Parameters(settings[0].bytes, _rounds(settings[1]), size));
  return derivator.process(utf8.encode(password));
}

/// A damaged file must not keep the phone busy for hours.
int _rounds(Der number) => number.number <= 5000000
    ? number.number
    : throw UnknownProtectionException();

Uint8List _run(BlockCipher engine, ParametersWithIV key, Uint8List data) =>
    (PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(engine))..init(
          false,
          PaddedBlockCipherParameters<ParametersWithIV, Null>(key, null),
        ))
        .process(data);

Certificate _certificate(Der certificate) {
  final parts = [
    // The version comes first, but may be missing.
    ...certificate[0].children.where((part) => part.tag != 0xA0),
  ];
  if (parts.length < 6) throw const FormatException('No certificate');
  return Certificate(
    serial: parts[0].hex,
    issuer: _person(parts[2]),
    validFrom: parts[3][0].time,
    validTo: parts[3][1].time,
    owner: _person(parts[4]),
  );
}

List<({String name, String value})> _person(Der person) => [
  for (final set in person.children)
    for (final part in set.children)
      (name: _names[part[0].id] ?? part[0].id, value: part[1].text),
];

const _names = {
  '2.5.4.3': 'Name',
  '2.5.4.4': 'Surname',
  '2.5.4.42': 'Given name',
  '2.5.4.5': 'Serial number',
  '2.5.4.6': 'Country',
  '2.5.4.7': 'City',
  '2.5.4.8': 'Region',
  '2.5.4.9': 'Address',
  '2.5.4.10': 'Organization',
  '2.5.4.11': 'Department',
  '2.5.4.12': 'Position',
  '2.5.4.15': 'Activity',
  '1.2.840.113549.1.9.1': 'Email',
  '0.9.2342.19200300.100.1.1': 'User ID (INN)',
  '0.9.2342.19200300.100.1.25': 'Domain',
  // Uzbekistan.
  '1.2.860.3.16.1.1': 'Organization INN',
  '1.2.860.3.16.1.2': 'PINFL',
};
