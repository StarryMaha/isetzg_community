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

Future<NativeWifiDetails?> readWindowsWifiInfo() async => null;
