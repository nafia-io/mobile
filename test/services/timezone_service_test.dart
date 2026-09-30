import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/timezone_service.dart';

/// Guards the value every authenticated request carries as `X-Timezone`. If this
/// resolves to null the server falls back to UTC, and any user not on UTC sees the
/// wrong month's figures around a date boundary — so both the happy path and the
/// never-throw contract matter.
void main() {
  // Required before touching the mock messenger — the binding owns it.
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_timezone');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => TimeZoneService.debugOverride(null));
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    TimeZoneService.debugOverride(null);
  });

  void mockPlatform(Object? Function() respond) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'getLocalTimezone') return null;
      return respond();
    });
  }

  test('caches the IANA identifier reported by the platform', () async {
    mockPlatform(() => 'America/Toronto');

    expect(await TimeZoneService.refresh(), 'America/Toronto');
    expect(TimeZoneService.current, 'America/Toronto');
  });

  test('is null before it has resolved, so the header is simply omitted', () {
    expect(TimeZoneService.current, isNull);
  });

  test('a platform failure never throws and leaves current null', () async {
    mockPlatform(() => throw PlatformException(code: 'unavailable'));

    expect(await TimeZoneService.refresh(), isNull);
    expect(TimeZoneService.current, isNull);
  });

  test(
    'a transient failure does not discard an already-resolved zone',
    () async {
      mockPlatform(() => 'Asia/Karachi');
      await TimeZoneService.refresh();

      mockPlatform(() => throw PlatformException(code: 'unavailable'));
      await TimeZoneService.refresh();

      // Downgrading a good zone to none would silently move the user to UTC.
      expect(TimeZoneService.current, 'Asia/Karachi');
    },
  );

  test('a blank identifier is ignored rather than cached', () async {
    mockPlatform(() => '   ');

    expect(await TimeZoneService.refresh(), isNull);
  });

  test('refresh picks up a new zone after the user travels', () async {
    mockPlatform(() => 'America/Toronto');
    await TimeZoneService.refresh();

    mockPlatform(() => 'Europe/Berlin');
    await TimeZoneService.refresh();

    expect(TimeZoneService.current, 'Europe/Berlin');
  });
}
