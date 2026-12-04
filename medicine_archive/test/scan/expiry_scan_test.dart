import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/expiry.dart';
import 'package:medicine_archive/scan/gs1.dart';
import 'package:medicine_archive/scan/label_parser.dart';

void main() {
  const parser = LabelParser();
  Expiry? read(List<String> lines) =>
      parser.parse([for (final l in lines) LabelLine(l, 20)]).expires;

  group('the printed expiry', () {
    test('after SCAD or SCADENZA', () {
      expect(read(['Tachipirina', 'SCAD. 03/2027']), const Expiry(2027, 3));
      expect(read(['Scadenza: 11-2026']), const Expiry(2026, 11));
      expect(read(['scad 05.28']), const Expiry(2028, 5));
    });

    test('after EXP or Use by, in English order too', () {
      expect(read(['EXP 2027-03']), const Expiry(2027, 3));
      expect(read(['Exp.: 09/27']), const Expiry(2027, 9));
      expect(read(['Use by 12 2026']), const Expiry(2026, 12));
    });

    test('with a day, the day is dropped', () {
      expect(read(['SCAD 15/04/2027']), const Expiry(2027, 4));
    });

    test('on the line after the keyword', () {
      expect(read(['LOTTO A123', 'SCAD.', '06/2027']), const Expiry(2027, 6));
    });

    test('next to a lot number on the same line', () {
      expect(read(['Lotto 4B21X  Scad 10/2026']), const Expiry(2026, 10));
    });

    test('not without a keyword: other dates on a box are not expiries', () {
      expect(read(['Tachipirina', 'Rev. 03/2021', '500 mg']), isNull);
    });

    test('not when the month is impossible', () {
      expect(read(['SCAD 13/2027']), isNull);
    });
  });

  group('the expiry in a GS1 Data Matrix', () {
    const gs = '\u001d';
    test('application identifier 17, YYMMDD', () {
      expect(Gs1.expiry('010801234567890117270331${gs}10ABC123'), const Expiry(2027, 3));
    });

    test('after variable-length fields that end with a separator', () {
      expect(
        Gs1.expiry('0108012345678901${gs}21XYZ987${gs}17261100${gs}10LOT'),
        const Expiry(2026, 11),
      );
      expect(Gs1.expiry('010801234567890121XYZ987${gs}17261100${gs}10LOT'), const Expiry(2026, 11));
    });

    test('with the symbology prefix and in human-readable form', () {
      expect(Gs1.expiry(']d2010801234567890117280131'), const Expiry(2028, 1));
      expect(Gs1.expiry('(01)08012345678901(17)261100(10)X1'), const Expiry(2026, 11));
    });

    test('none in other barcodes', () {
      expect(Gs1.expiry('0D4YD5'), isNull);
      expect(Gs1.expiry('A012745093'), isNull);
    });
  });
}
