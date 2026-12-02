// Web implementation of the small subset of the Network Information API that
// browsers expose. SSID, local IP and link speed are deliberately not
// available to web pages; the dashboard explains that.
import 'package:web/web.dart' as web;

class WebNetworkInfo {
  final String? effectiveType;
  final double? downlinkMbps;
  final int? rttMs;
  final bool saveData;

  const WebNetworkInfo({
    this.effectiveType,
    this.downlinkMbps,
    this.rttMs,
    this.saveData = false,
  });
}

Future<WebNetworkInfo> readWebNetworkInfo() async {
  try {
    final connection = web.window.navigator.connection;
    return WebNetworkInfo(
      effectiveType: connection.effectiveType,
      downlinkMbps: connection.downlink.toDouble(),
      rttMs: connection.rtt,
      saveData: connection.saveData,
    );
  } catch (_) {
    return const WebNetworkInfo();
  }
}
