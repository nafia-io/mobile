import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/notification_preferences.dart';

void main() {
  group('NotificationTopic wire values', () {
    test('every topic round-trips through its wire name', () {
      for (final topic in NotificationTopic.values) {
        expect(NotificationTopicWire.fromWire(topic.wire), topic);
      }
    });

    test('review is the backend REVIEW topic', () {
      expect(NotificationTopic.review.wire, 'REVIEW');
    });

    test('an unknown topic from a newer server is ignored, not fatal', () {
      final prefs = NotificationPreferences.fromJson({
        'notificationsEnabled': true,
        'topics': {'REVIEW': false, 'SOMETHING_NEW': false},
      });

      expect(prefs.topics, {NotificationTopic.review: false});
    });
  });

  group('NotificationPreferences.allows', () {
    test('review is on until it is muted, independent of transactions', () {
      expect(
        const NotificationPreferences().allows(NotificationTopic.review),
        isTrue,
      );

      final transactionsMuted = const NotificationPreferences().withTopic(
        NotificationTopic.transactions,
        false,
      );
      expect(transactionsMuted.allows(NotificationTopic.review), isTrue);

      final reviewMuted = const NotificationPreferences().withTopic(
        NotificationTopic.review,
        false,
      );
      expect(reviewMuted.allows(NotificationTopic.review), isFalse);
      expect(reviewMuted.allows(NotificationTopic.transactions), isTrue);
    });
  });
}
