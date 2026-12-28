import 'dart:typed_data';

import 'package:doc_viewer/features/certificate/der.dart';
import 'package:doc_viewer/features/certificate/pfx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const folder = 'test/certificates';

  for (final name in ['new.pfx', 'des.pfx', 'rc2.pfx']) {
    test('$name opens with its password only', () async {
      final path = '$folder/$name';
      await expectLater(
        readCertificates(path, ''),
        throwsA(isA<WrongPasswordException>()),
      );
      await expectLater(
        readCertificates(path, 'sinov2'),
        throwsA(isA<WrongPasswordException>()),
      );
      final file = await readCertificates(path, 'sinov1');
      expect(file.hasKey, isTrue);
      final certificate = file.certificates.single;
      expect(certificate.owner, [
        (name: 'Name', value: 'SINOV O‘QUVCHI'),
        (name: 'Surname', value: 'Sinov'),
        (name: 'Organization', value: 'TEST MCHJ'),
        (name: 'User ID (INN)', value: '123456789'),
        (name: 'PINFL', value: '12345678901234'),
      ]);
      expect(certificate.validTo!.year, greaterThan(2100));
    });
  }

  for (final name in ['der.cer', 'pem.crt']) {
    test('$name needs no password', () async {
      final file = await readCertificates('$folder/$name', '');
      expect(file.hasKey, isFalse);
      expect(
        Certificate.nameOf(file.certificates.single.owner),
        contains('SINOV'),
      );
    });
  }

  test('values without a length and in pieces', () {
    final value = Der.parse(
      Uint8List.fromList([
        0x30, 0x80, 0x24, 0x80, 4, 2, 1, 2, 4, 1, 3, 0, 0, 2, 1, 7, 0, 0, //
      ]),
    );
    expect(value[0].bytes, [1, 2, 3]);
    expect(value[1].number, 7);
  });
}
