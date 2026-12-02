import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:iset_community/models/app_notification.dart';
import 'package:iset_community/models/user.dart';
import 'package:iset_community/screens/home_screen.dart';
import 'package:iset_community/services/api_client.dart';
import 'package:iset_community/services/wifi/speed_test.dart';
import 'package:iset_community/services/wifi/wifi_info.dart';
import 'package:iset_community/services/wifi/wifi_native.dart';
import 'package:iset_community/state/auth_provider.dart';
import 'package:iset_community/state/notifications_provider.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(client: _NoopClient());

  final List<int> deletedIds = [];

  @override
  Future<AppUser> fetchMe(String token) async =>
      const AppUser(id: 1, studentId: 'S001', name: 'Hassan');

  @override
  Future<List<AppUser>> fetchUsers(String token) async => const [
        AppUser(id: 2, studentId: 'S002', name: 'Amira Ben Salah'),
      ];

  @override
  Future<List<AppUser>> searchUsers(String token, String query) async => const [
        AppUser(id: 2, studentId: 'S002', name: 'Amira Ben Salah'),
      ];

  @override
  Future<(List<AppNotification>, int)> fetchNotifications(String token) async {
    return (
      const [
        AppNotification(
          id: 10,
          type: 'announcement',
          title: 'Campus Wi-Fi updated',
          body: 'New access points in Block B',
          read: false,
          createdAt: '2026-12-02T10:00:00Z',
        ),
      ],
      1,
    );
  }

  @override
  Future<void> markNotificationRead(String token, int id) async {}

  @override
  Future<void> markAllNotificationsRead(String token) async {}

  @override
  Future<void> deleteNotification(String token, int id) async {
    deletedIds.add(id);
  }
}

class _NoopClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(const Stream.empty(), 200);
  }
}

class _SpeedClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/ping')) {
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"ok":true}')),
        200,
      );
    }
    if (request.method == 'POST' && request.url.path.endsWith('/speedtest')) {
      await request.finalize().drain<void>();
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"ok":true,"received_bytes":1024}')),
        200,
      );
    }
    if (request.method == 'GET' && request.url.path.endsWith('/speedtest')) {
      final bytes = Uint8List(64 * 1024);
      return http.StreamedResponse(Stream.value(bytes), 200);
    }
    return http.StreamedResponse(const Stream.empty(), 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parseNetshWlanOutput parses Windows WLAN details', () {
    const sample = '''
    Name                   : Wi-Fi
    State                  : connected
    SSID                   : ISET-Campus
    AP BSSID               : aa:bb:cc:dd:ee:ff
    Channel                : 36
    Receive rate (Mbps)    : 866.7
    Transmit rate (Mbps)   : 780
    Signal                 : 84%
    ''';

    final parsed = parseNetshWlanOutput(sample);
    expect(parsed.ssid, 'ISET-Campus');
    expect(parsed.bssid, 'aa:bb:cc:dd:ee:ff');
    expect(parsed.linkSpeedMbps, 780);
    expect(parsed.signalPercent, 84);
    expect(parsed.frequencyMhz, 5180);

    final info = WifiInfo(
      ssid: parsed.ssid,
      signalPercent: parsed.signalPercent,
      linkSpeedMbps: parsed.linkSpeedMbps,
    );
    expect(info.signalLabel, 'Excellent');
    expect(info.signalStrength, closeTo(0.84, 0.001));
  });

  test('SpeedTestService measures ping, download and upload', () async {
    final service = SpeedTestService(client: _SpeedClient());
    final result = await service.run(bytes: 64 * 1024, uploadBytes: 1024);

    expect(result.pingMs, isNotNull);
    expect(result.bytes, 64 * 1024);
    expect(result.downloadMbps, greaterThan(0));
    expect(result.uploadMbps, isNotNull);
    expect(result.uploadMbps!, greaterThan(0));
  });

  test('NotificationsProvider handles live events and dismissal', () async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_id': 1,
      'student_id': 'S001',
      'user_name': 'Hassan',
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeApiClient();
    final auth = AuthProvider(api, prefs);
    await auth.restore();

    final provider = NotificationsProvider(api);
    provider.update(auth);
    await Future<void>.delayed(Duration.zero);

    expect(provider.items.length, 1);
    expect(provider.unread, 1);

    provider.receiveLive({
      'id': 11,
      'type': 'message',
      'title': 'Amira sent you a message',
      'body': 'Salut!',
      'read': false,
      'created_at': '2026-12-02T10:05:00Z',
    });

    expect(provider.items.length, 2);
    expect(provider.items.first.id, 11);
    expect(provider.unread, 2);

    await provider.dismiss(provider.items.first);
    expect(api.deletedIds, [11]);
    expect(provider.items.length, 1);
    expect(provider.unread, 1);
    provider.dispose();
  });

  testWidgets('HomeScreen search matches deep guide keywords and students',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_id': 1,
      'student_id': 'S001',
      'user_name': 'Hassan',
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeApiClient();
    final auth = AuthProvider(api, prefs);
    await auth.restore();
    final notifications = NotificationsProvider(api)..update(auth);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<NotificationsProvider>.value(
              value: notifications),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HomeScreen(isGuest: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'DSI');
    await tester.pump();
    expect(find.text('Departments & streams'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Amira');
    await tester.pump();
    expect(find.text('Amira Ben Salah'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 350));
    notifications.dispose();
  });
}
