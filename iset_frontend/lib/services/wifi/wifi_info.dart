import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import 'wifi_native_stub.dart' if (dart.library.io) 'wifi_native.dart';
import 'wifi_web_stub.dart' if (dart.library.js_interop) 'wifi_web.dart';

class WifiInfo {
  final String? ssid;
  final String? ip;
  final String? gateway;
  final String? bssid;
  final String? subnetMask;
  final int? linkSpeedMbps;
  final int? rssi;
  final int? signalPercent;
  final int? frequencyMhz;
  final String? effectiveType;
  final double? browserDownlinkMbps;
  final int? browserRttMs;
  final bool browserLimited;
  final bool isConnected;

  const WifiInfo({
    this.ssid,
    this.ip,
    this.gateway,
    this.bssid,
    this.subnetMask,
    this.linkSpeedMbps,
    this.rssi,
    this.signalPercent,
    this.frequencyMhz,
    this.effectiveType,
    this.browserDownlinkMbps,
    this.browserRttMs,
    this.browserLimited = false,
    this.isConnected = false,
  });

  bool get hasWifiDetails =>
      (ssid != null && ssid!.isNotEmpty) || linkSpeedMbps != null;

  bool get hasSignal => rssi != null || signalPercent != null;

  String get signalLabel {
    final pct = signalPercent;
    if (rssi == null && pct != null) {
      if (pct >= 80) return 'Excellent';
      if (pct >= 60) return 'Good';
      if (pct >= 40) return 'Fair';
      return 'Weak';
    }
    final value = rssi;
    if (value == null) return 'Unknown';
    if (value >= -50) return 'Excellent';
    if (value >= -60) return 'Good';
    if (value >= -70) return 'Fair';
    return 'Weak';
  }

  /// 0..1 value used by the signal bar.
  double get signalStrength {
    if (rssi == null && signalPercent != null) {
      return (signalPercent!.clamp(0, 100)) / 100;
    }
    final value = rssi;
    if (value == null) return 0;
    final clamped = value.clamp(-100, -30);
    return (clamped + 100) / 70;
  }
}

class WifiInfoService {
  static const _deviceChannel = MethodChannel('com.iset.community/device');
  final NetworkInfo _network = NetworkInfo();

  Future<WifiInfo> read() async {
    if (kIsWeb) {
      final web = await readWebNetworkInfo();
      return WifiInfo(
        effectiveType: web.effectiveType,
        browserDownlinkMbps: web.downlinkMbps,
        browserRttMs: web.rttMs,
        browserLimited: true,
        isConnected: (web.effectiveType != null && web.effectiveType!.isNotEmpty) ||
            web.downlinkMbps != null,
      );
    }

    String? ssid;
    String? ip;
    String? gateway;
    String? bssid;
    String? subnetMask;
    int? linkSpeed;
    int? rssi;
    int? signalPercent;
    int? frequency;
    bool? wifiConnected;

    try {
      ssid = _cleanSsid(await _network.getWifiName());
    } catch (_) {}
    try {
      ip = _nonEmpty(await _network.getWifiIP());
    } catch (_) {}
    try {
      gateway = _nonEmpty(await _network.getWifiGatewayIP());
    } catch (_) {}
    try {
      bssid = _cleanBssid(await _network.getWifiBSSID());
    } catch (_) {}
    try {
      subnetMask = _nonEmpty(await _network.getWifiSubmask());
    } catch (_) {}

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final details = await _deviceChannel
            .invokeMapMethod<String, dynamic>('wifiDetails');
        linkSpeed = _asInt(details?['linkSpeedMbps']) ??
            _asInt(details?['txLinkSpeedMbps']) ??
            _asInt(details?['rxLinkSpeedMbps']);
        rssi = _asInt(details?['rssi']);
        frequency = _asInt(details?['frequencyMhz']);
        ssid ??= _cleanSsid(details?['ssid']?.toString());
        ip ??= _nonEmpty(details?['ipAddress']?.toString());
        gateway ??= _nonEmpty(details?['gateway']?.toString());
        subnetMask ??= _nonEmpty(details?['subnetMask']?.toString());
        bssid ??= _cleanBssid(details?['bssid']?.toString());
        if (details?['wifiConnected'] is bool) {
          wifiConnected = details!['wifiConnected'] as bool;
        }
      } catch (_) {
        // The Android channel is optional; the dashboard still works without it.
      }
    } else if (defaultTargetPlatform == TargetPlatform.windows) {
      try {
        final win = await readWindowsWifiInfo();
        if (win != null) {
          ssid ??= _cleanSsid(win.ssid);
          bssid ??= _cleanBssid(win.bssid);
          ip ??= _nonEmpty(win.ip);
          linkSpeed ??= win.linkSpeedMbps;
          signalPercent ??= win.signalPercent;
          frequency ??= win.frequencyMhz;
        }
      } catch (_) {}
    }

    final connected = wifiConnected ??
        ((ip != null && ip.isNotEmpty) || (ssid != null && ssid.isNotEmpty));

    return WifiInfo(
      ssid: ssid,
      ip: ip,
      gateway: gateway,
      bssid: bssid,
      subnetMask: subnetMask,
      linkSpeedMbps: linkSpeed,
      rssi: rssi,
      signalPercent: signalPercent,
      frequencyMhz: frequency,
      isConnected: connected,
    );
  }

  /// Android hides the SSID until a location permission is granted. The
  /// dashboard calls this from an explicit button, never automatically.
  Future<bool> requestWifiDetailsPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final status = await Permission.locationWhenInUse.request();
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  static String? _cleanSsid(String? value) {
    if (value == null) return null;
    final cleaned = value.replaceAll('"', '').trim();
    if (cleaned.isEmpty ||
        cleaned.toLowerCase() == '<unknown ssid>' ||
        cleaned == '0x') {
      return null;
    }
    return cleaned;
  }

  static String? _cleanBssid(String? value) {
    if (value == null) return null;
    final cleaned = value.trim();
    if (cleaned.isEmpty || cleaned == '02:00:00:00:00:00') {
      return null;
    }
    return cleaned;
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final cleaned = value.trim();
    if (cleaned.isEmpty || cleaned == '0.0.0.0') return null;
    return cleaned;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }
}
