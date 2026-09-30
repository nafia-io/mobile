import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/widgets/tags/tag_swatches.dart';

Tag _t(String id, String? color) => Tag(id: id, name: id, color: color);

void main() {
  group('nextTagSwatch', () {
    test('an empty list starts at the first swatch', () {
      expect(nextTagSwatch(const []), kTagSwatches.first);
    });

    test('skips a colour that is already in use', () {
      expect(nextTagSwatch([_t('a', kTagSwatches[0])]), kTagSwatches[1]);
    });

    test('walks the whole palette before any colour repeats', () {
      final tags = <Tag>[];
      final picked = <String>[];
      for (var i = 0; i < kTagSwatches.length; i++) {
        final hex = nextTagSwatch(tags);
        picked.add(hex);
        tags.add(_t('t$i', hex));
      }
      expect(picked.toSet().length, kTagSwatches.length);
    });

    test('once every colour is used, repeats the least-used one', () {
      final tags = [
        for (final hex in kTagSwatches) _t(hex, hex),
        _t('extra', kTagSwatches[0]),
      ];
      // First swatch now has two; every other has one — so the first of
      // those, in palette order.
      expect(nextTagSwatch(tags), kTagSwatches[1]);
    });

    test('a tag with no colour counts as the brand blue it renders as', () {
      expect(nextTagSwatch([_t('a', null)]), kTagSwatches[1]);
    });

    test(
      'matches hex case-insensitively, and ignores a colour off-palette',
      () {
        expect(
          nextTagSwatch([_t('a', kTagSwatches[0].toLowerCase())]),
          kTagSwatches[1],
        );
        expect(nextTagSwatch([_t('a', '#123456')]), kTagSwatches.first);
      },
    );

    test('is deterministic', () {
      final tags = [_t('a', kTagSwatches[3]), _t('b', null)];
      expect(nextTagSwatch(tags), nextTagSwatch(tags));
    });
  });
}
