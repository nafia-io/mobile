import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/tax_receipts/donor_form_parts.dart';

void main() {
  group('Canadian postal codes', () {
    const f = PostalCodeFormatter('CA');
    test('are upper-cased and spaced as they are typed', () {
      expect(f.format('m5j2n8'), 'M5J 2N8');
      expect(f.format('M5J'), 'M5J');
      expect(f.format('m5j 2'), 'M5J 2');
    });
    test('drop stray punctuation and extra characters', () {
      expect(f.format('m5j-2n8!!'), 'M5J 2N8');
      expect(f.format('M5J2N8999'), 'M5J 2N8');
    });
  });

  group('US ZIP codes', () {
    const f = PostalCodeFormatter('US');
    test('stay five digits until a ZIP+4 is typed', () {
      expect(f.format('02139'), '02139');
      expect(f.format('0213'), '0213');
    });
    test('get their hyphen for ZIP+4 and refuse letters', () {
      expect(f.format('021391234'), '02139-1234');
      expect(f.format('02139-1234'), '02139-1234');
      expect(f.format('M5J 2N8'), '528');
    });
  });
}
