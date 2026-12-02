import 'dart:io';

class NativeWifiDetails {
  final String? ssid;
  final String? bssid;
  final String? ip;
  final int? linkSpeedMbps;
  final int? signalPercent;
  final int? frequencyMhz;

  const NativeWifiDetails({
    this.ssid,
    this.bssid,
    this.ip,
    this.linkSpeedMbps,
    this.signalPercent,
    this.frequencyMhz,
  });
}

/// Reads active Wi-Fi interface metrics on Windows via `netsh wlan show interfaces`
/// and local IPv4 interfaces. Returns null on non-Windows platforms.
Future<NativeWifiDetails?> readWindowsWifiInfo() async {
  if (!Platform.isWindows) return null;

  String? ssid;
  String? bssid;
  int? linkSpeedMbps;
  int? signalPercent;
  int? frequencyMhz;

  try {
    final result = await Process.run('netsh', ['wlan', 'show', 'interfaces']);
    if (result.exitCode == 0) {
      final parsed = parseNetshWlanOutput(result.stdout.toString());
      ssid = parsed.ssid;
      bssid = parsed.bssid;
      linkSpeedMbps = parsed.linkSpeedMbps;
      signalPercent = parsed.signalPercent;
      frequencyMhz = parsed.frequencyMhz;
    }
  } catch (_) {}

  String? ip;
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    // Prefer Wi-Fi / WLAN adapter address when present.
    for (final iface in interfaces) {
      final name = iface.name.toLowerCase();
      if ((name.contains('wi-fi') || name.contains('wlan')) &&
          iface.addresses.isNotEmpty) {
        ip = iface.addresses.first.address;
        break;
      }
    }
    if (ip == null && interfaces.isNotEmpty && interfaces.first.addresses.isNotEmpty) {
      ip = interfaces.first.addresses.first.address;
    }
  } catch (_) {}

  if (ssid == null && bssid == null && ip == null && linkSpeedMbps == null) {
    return null;
  }

  return NativeWifiDetails(
    ssid: ssid,
    bssid: bssid,
    ip: ip,
    linkSpeedMbps: linkSpeedMbps,
    signalPercent: signalPercent,
    frequencyMhz: frequencyMhz,
  );
}

NativeWifiDetails parseNetshWlanOutput(String output) {
  String? ssid;
  String? bssid;
  int? rxRate;
  int? txRate;
  int? signalPercent;
  int? channel;
  String? band;
  bool connected = true;

  for (final rawLine in output.split(RegExp(r'\r?\n'))) {
    final idx = rawLine.indexOf(':');
    if (idx <= 0) continue;
    final key = rawLine.substring(0, idx).trim().toLowerCase();
    final value = rawLine.substring(idx + 1).trim();
    if (value.isEmpty) continue;

    if (key == 'state') {
      connected = value.toLowerCase() == 'connected';
    } else if (key == 'ssid') {
      ssid = value;
    } else if (key == 'bssid' || key == 'ap bssid') {
      bssid = value;
    } else if (key.startsWith('receive rate')) {
      rxRate = double.tryParse(value.split(' ').first)?.round();
    } else if (key.startsWith('transmit rate')) {
      txRate = double.tryParse(value.split(' ').first)?.round();
    } else if (key == 'signal') {
      signalPercent = int.tryParse(value.replaceAll('%', '').trim());
    } else if (key == 'channel') {
      channel = int.tryParse(value);
    } else if (key == 'band') {
      band = value;
    }
  }

  if (!connected) {
    return const NativeWifiDetails();
  }

  int? freq;
  if (channel != null) {
    if (channel >= 1 && channel <= 13) {
      freq = 2407 + channel * 5;
    } else if (channel == 14) {
      freq = 2484;
    } else if (channel >= 32 && channel <= 177) {
      freq = 5000 + channel * 5;
    }
  } else if (band != null && band.contains('5')) {
    freq = 5000;
  } else if (band != null && band.contains('2.4')) {
    freq = 2400;
  }

  return NativeWifiDetails(
    ssid: ssid,
    bssid: bssid,
    linkSpeedMbps: txRate ?? rxRate,
    signalPercent: signalPercent,
    frequencyMhz: freq,
  );
}
