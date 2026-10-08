import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/notification_style.dart';

void main() {
  test('every icon the server names for a goal card has a glyph in this build', () {
    // The server stores a slug and this build owns the glyphs (an unknown one falls back to a bell).
    // If GoalNotifications.kt names an icon this map lacks, the card would silently show the bell.
    final src = File('../api/src/main/kotlin/io/nafia/service/GoalNotifications.kt');
    if (!src.existsSync()) return; // the api is not checked out beside the app
    final slugs = RegExp(r'icon = "([a-z_]+)"')
        .allMatches(src.readAsStringSync())
        .map((m) => m.group(1)!)
        .toSet();
    expect(slugs, isNotEmpty);
    for (final slug in slugs) {
      expect(
        kNotificationIcons.containsKey(slug),
        isTrue,
        reason: 'goal card icon "$slug" has no glyph in kNotificationIcons',
      );
    }
  });
}
