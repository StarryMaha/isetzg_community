import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/wifi/speed_test.dart';
import '../services/wifi/wifi_info.dart';
import '../theme.dart';

class WifiDashboardScreen extends StatefulWidget {
  const WifiDashboardScreen({super.key});

  @override
  State<WifiDashboardScreen> createState() => _WifiDashboardScreenState();
}

class _WifiDashboardScreenState extends State<WifiDashboardScreen> {
  final WifiInfoService _infoService = WifiInfoService();
  final SpeedTestService _speedService = SpeedTestService();

  WifiInfo? _info;
  SpeedTestResult? _speed;
  final List<(DateTime, SpeedTestResult)> _history = [];
  bool _loadingInfo = true;
  bool _testing = false;
  bool _liveTracking = true;
  String? _infoError;
  String? _speedError;
  DateTime? _infoUpdated;
  DateTime? _speedUpdated;
  int _secondsUntilTest = 30;

  Timer? _infoTimer;
  Timer? _speedTimer;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _refreshInfo();
    _runSpeedTest();
    _infoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_liveTracking) _refreshInfo(silent: true);
    });
    _speedTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_liveTracking) _runSpeedTest(silent: true);
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_liveTracking) return;
      setState(() {
        _secondsUntilTest = math.max(0, _secondsUntilTest - 1);
      });
    });
  }

  @override
  void dispose() {
    _infoTimer?.cancel();
    _speedTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshInfo({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loadingInfo = true;
        _infoError = null;
      });
    }
    try {
      final info = await _infoService.read();
      if (!mounted) return;
      setState(() {
        _info = info;
        _infoError = null;
        _infoUpdated = DateTime.now();
        _loadingInfo = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _infoError = 'Could not read the network details.';
        _loadingInfo = false;
      });
    }
  }

  Future<void> _runSpeedTest({bool silent = false}) async {
    if (_testing) return;
    if (!silent) {
      setState(() {
        _testing = true;
        _speedError = null;
      });
    } else {
      _testing = true;
    }
    try {
      final result = await _speedService.run();
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _speed = result;
        _history.insert(0, (now, result));
        if (_history.length > 5) _history.removeLast();
        _speedError = null;
        _speedUpdated = now;
        _secondsUntilTest = 30;
        _testing = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _speedError = error.message;
        _secondsUntilTest = 30;
        _testing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _speedError = 'The speed test could not reach the backend.';
        _secondsUntilTest = 30;
        _testing = false;
      });
    }
  }

  Future<void> _enableWifiDetails() async {
    final granted = await _infoService.requestWifiDetailsPermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Permission denied. Android hides Wi-Fi details without it.'),
        ),
      );
      return;
    }
    await _refreshInfo();
  }

  String get _ssid {
    final value = _info?.ssid;
    if (value != null && value.isNotEmpty) return value;
    return kIsWeb ? 'Browser session' : 'Wi-Fi network';
  }

  bool get _connected =>
      (_info?.isConnected ?? false) ||
      (_info?.ip != null && _info!.ip!.isNotEmpty) ||
      (_info?.effectiveType != null && _info!.effectiveType!.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Wi-Fi'),
        actions: [
          IconButton(
            tooltip: _liveTracking ? 'Pause live tracking' : 'Resume live tracking',
            onPressed: () => setState(() => _liveTracking = !_liveTracking),
            icon: Icon(
              _liveTracking ? Icons.pause_circle_outline : Icons.play_circle_outline,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              _refreshInfo();
              _runSpeedTest();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _refreshInfo();
          await _runSpeedTest();
        },
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _statusCard(),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    label: 'Download',
                    value: _testing && _speed == null
                        ? '…'
                        : _speed == null
                            ? '—'
                            : _formatMbps(_speed!.downloadMbps),
                    unit: 'Mbps',
                    icon: Icons.download_outlined,
                    accent: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricCard(
                    label: 'Upload',
                    value: _testing && _speed == null
                        ? '…'
                        : _speed?.uploadMbps == null
                            ? '—'
                            : _formatMbps(_speed!.uploadMbps!),
                    unit: 'Mbps',
                    icon: Icons.upload_outlined,
                    accent: const Color(0xFFA78BFA),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    label: 'Ping',
                    value: _speed?.pingMs?.toString() ??
                        (info?.browserRttMs?.toString() ?? '—'),
                    unit: 'ms',
                    icon: Icons.network_ping,
                    accent: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricCard(
                    label: 'Link speed',
                    value: info?.linkSpeedMbps?.toString() ?? '—',
                    unit: 'Mbps',
                    icon: Icons.link,
                    accent: const Color(0xFF6EB7FF),
                  ),
                ),
              ],
            ),
            if (_speedError != null) ...[
              const SizedBox(height: 12),
              _ErrorBanner(
                message: _speedError!,
                onRetry: _runSpeedTest,
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text('Connection details',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                if (_loadingInfo)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _detailsGrid(info),
            if (_infoError != null) ...[
              const SizedBox(height: 10),
              _ErrorBanner(message: _infoError!, onRetry: _refreshInfo),
            ],
            if (!kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android &&
                (info?.ssid == null || info!.ssid!.isEmpty)) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _enableWifiDetails,
                icon: const Icon(Icons.lock_open),
                label: const Text('Allow Wi-Fi details'),
              ),
            ],
            const SizedBox(height: 20),
            _speedTestCard(),
            if (kIsWeb) ...[
              const SizedBox(height: 14),
              const _InfoNote(
                icon: Icons.info_outline,
                text:
                    'Browsers do not expose the SSID, local IP address or link speed. '
                    'Download and ping are measured against the ISET backend. '
                    'Use the Android app for the full Wi-Fi details.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusCard() {
    final updated = _infoUpdated;
    final info = _info;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _connected
              ? AppColors.primary.withValues(alpha: 0.35)
              : AppColors.surface2,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: (_connected ? AppColors.primary : AppColors.muted)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  _connected ? Icons.wifi : Icons.wifi_off,
                  color: _connected ? AppColors.primary : AppColors.muted,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_ssid,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: !_liveTracking
                                ? AppColors.accent
                                : _connected
                                    ? AppColors.primary
                                    : AppColors.muted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          !_liveTracking
                              ? 'Tracking paused'
                              : _connected
                                  ? 'Live monitoring (every 5s)'
                                  : 'Checking connection…',
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 13),
                        ),
                      ],
                    ),
                    if (updated != null)
                      Text(
                        'Updated ${_timeLabel(updated)}',
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (info != null && info.hasSignal) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'Signal: ${info.signalLabel}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const Spacer(),
                Text(
                  info.rssi != null
                      ? '${info.rssi} dBm'
                      : '${info.signalPercent}%',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: info.signalStrength,
                minHeight: 6,
                backgroundColor: AppColors.surface2,
                color: info.signalStrength >= 0.6
                    ? AppColors.primary
                    : info.signalStrength >= 0.35
                        ? AppColors.accent
                        : Colors.redAccent,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailsGrid(WifiInfo? info) {
    final items = <_Detail>[
      _Detail('IP address', _value(info?.ip), Icons.lan_outlined),
      _Detail('Gateway', _value(info?.gateway), Icons.router_outlined),
      _Detail('BSSID', _value(info?.bssid), Icons.fingerprint),
      _Detail('Subnet mask', _value(info?.subnetMask), Icons.grid_on_outlined),
      _Detail(
        'Frequency',
        info?.frequencyMhz == null ? '—' : '${info!.frequencyMhz} MHz',
        Icons.radio_outlined,
      ),
      _Detail(
        'Signal',
        info?.rssi != null
            ? '${info!.signalLabel} (${info.rssi} dBm)'
            : info?.signalPercent != null
                ? '${info!.signalLabel} (${info.signalPercent}%)'
                : '—',
        Icons.signal_wifi_4_bar,
      ),
      if (info?.effectiveType != null)
        _Detail('Browser type', info!.effectiveType!.toUpperCase(),
            Icons.devices_other),
      if (info?.browserDownlinkMbps != null)
        _Detail(
          'Browser estimate',
          '${_formatMbps(info!.browserDownlinkMbps!)} Mbps',
          Icons.trending_down,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth > 520;
        final width =
            twoColumns ? (constraints.maxWidth - 10) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 18, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.label,
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(
                              item.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _speedTestCard() {
    final updated = _speedUpdated;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.speed, color: AppColors.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Speed test',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (updated != null)
                Text(_timeLabel(updated),
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _testing
                ? 'Measuring download speed and latency…'
                : 'Runs automatically every 30 seconds while this screen is open.',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (_speed != null && !_testing) ...[
            const SizedBox(height: 12),
            Text(
              '${_formatMbps(_speed!.downloadMbps)} Mbps down'
              '${_speed!.uploadMbps == null ? '' : ' · ${_formatMbps(_speed!.uploadMbps!)} Mbps up'} · '
              '${_speed!.pingMs ?? '—'} ms ping · '
              '${(_speed!.bytes / 1024 / 1024).toStringAsFixed(1)} MB in '
              '${(_speed!.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s',
              style: const TextStyle(fontSize: 13),
            ),
          ],
          if (_history.length > 1) ...[
            const SizedBox(height: 12),
            const Text('Recent checks',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 6),
            for (final entry in _history.skip(1).take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${_timeLabel(entry.$1)} · '
                  '${_formatMbps(entry.$2.downloadMbps)}↓'
                  '${entry.$2.uploadMbps == null ? '' : ' / ${_formatMbps(entry.$2.uploadMbps!)}↑'} Mbps'
                  ' · ${entry.$2.pingMs ?? '—'} ms',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _testing ? null : _runSpeedTest,
            icon: _testing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(_testing
                ? 'Testing…'
                : _liveTracking
                    ? 'Run speed test now (next in ${_secondsUntilTest}s)'
                    : 'Run speed test now'),
          ),
        ],
      ),
    );
  }

  static String _value(String? value) =>
      value == null || value.isEmpty ? '—' : value;

  static String _formatMbps(double value) {
    if (value >= 100) return value.toStringAsFixed(0);
    if (value >= 10) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }

  static String _timeLabel(DateTime time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    final s = time.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class _Detail {
  final String label;
  final String value;
  final IconData icon;
  const _Detail(this.label, this.value, this.icon);
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color accent;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ),
          Text(unit,
              style: const TextStyle(color: AppColors.muted, fontSize: 11)),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface2.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
