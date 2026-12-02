import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../config.dart';
import '../api_client.dart';

class SpeedTestResult {
  final int? pingMs;
  final double downloadMbps;
  final double? uploadMbps;
  final int bytes;
  final Duration elapsed;

  const SpeedTestResult({
    required this.pingMs,
    required this.downloadMbps,
    this.uploadMbps,
    required this.bytes,
    required this.elapsed,
  });
}

/// Measures latency, download and upload throughput against the ISET backend.
/// The backend is on the campus LAN, so this is a practical campus Wi-Fi test.
class SpeedTestService {
  SpeedTestService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<SpeedTestResult> run({
    int bytes = 3 * 1024 * 1024,
    int uploadBytes = 1024 * 1024,
  }) async {
    final ping = await _ping();
    final stopwatch = Stopwatch()..start();
    late http.Response response;
    try {
      response = await _client
          .get(Uri.parse(apiUrl('/api/network/speedtest?bytes=$bytes')))
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw const ApiException(
        'Speed test timed out. The backend may be unreachable.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const ApiException(
        'Speed test failed. Check that the backend is running.',
        isNetworkError: true,
      );
    }
    stopwatch.stop();

    if (response.statusCode != 200) {
      throw ApiException('Speed test failed (${response.statusCode})');
    }

    final received = response.bodyBytes.length;
    final seconds = math.max(stopwatch.elapsedMicroseconds / 1000000, 0.001);
    final mbps = received * 8 / seconds / 1000000;
    final uploadMbps = await _measureUpload(uploadBytes);

    return SpeedTestResult(
      pingMs: ping,
      downloadMbps: mbps,
      uploadMbps: uploadMbps,
      bytes: received,
      elapsed: stopwatch.elapsed,
    );
  }

  Future<double?> _measureUpload(int uploadBytes) async {
    if (uploadBytes <= 0) return null;
    try {
      final payload = Uint8List(uploadBytes);
      final stopwatch = Stopwatch()..start();
      final response = await _client
          .post(
            Uri.parse(apiUrl('/api/network/speedtest')),
            headers: const {'Content-Type': 'application/octet-stream'},
            body: payload,
          )
          .timeout(const Duration(seconds: 20));
      stopwatch.stop();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final seconds = math.max(stopwatch.elapsedMicroseconds / 1000000, 0.001);
      return uploadBytes * 8 / seconds / 1000000;
    } catch (_) {
      return null;
    }
  }

  Future<int?> _ping() async {
    final samples = <int>[];
    for (var i = 0; i < 3; i++) {
      final stopwatch = Stopwatch()..start();
      try {
        final response = await _client
            .get(Uri.parse(apiUrl('/api/network/ping')))
            .timeout(const Duration(seconds: 4));
        stopwatch.stop();
        if (response.statusCode == 200) {
          samples.add(stopwatch.elapsedMilliseconds);
        }
      } on TimeoutException {
        return null;
      } on http.ClientException {
        return null;
      }
    }
    if (samples.isEmpty) return null;
    samples.sort();
    return samples.first;
  }
}
