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
  return const WebNetworkInfo();
}
