import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/vpn_channel.dart';

/// Displays the last ≤500 lines from the Go runtime log.
/// Auto-refreshes every 2 seconds while the screen is open.
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  final _scrollCtrl = ScrollController();
  Timer? _timer;
  String _logs = '';
  bool _loading = true;
  bool _autoScroll = true;
  bool _vpnRunning = false;
  bool _logEnabled = false;
  bool _changingLogSetting = false;

  @override
  void initState() {
    super.initState();
    _refreshRuntimeState();
    _fetchLogs();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshRuntimeState();
      _fetchLogs();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchLogs() async {
    try {
      final logs = await VpnPlatformService.getLogs();
      if (!mounted) return;
      setState(() {
        _logs = logs.isEmpty ? '(no logs yet)' : logs;
        _loading = false;
      });
      if (_autoScroll && _scrollCtrl.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollCtrl.hasClients) {
            _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshRuntimeState() async {
    try {
      final running = await VpnPlatformService.isRunning();
      final logEnabled = await VpnPlatformService.isLogEnabled();
      if (!mounted) return;
      setState(() {
        _vpnRunning = running;
        _logEnabled = logEnabled;
      });
    } catch (_) {}
  }

  Future<void> _copyToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _logs));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Logs copied to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _clearLogs() async {
    await VpnPlatformService.clearLogs();
    if (!mounted) return;
    setState(() => _logs = '(cleared from source)');
    await _fetchLogs();
  }

  Future<void> _setLogEnabled(bool enabled) async {
    if (_vpnRunning) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Disconnect first. Log setting only applies before connect.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() => _changingLogSetting = true);
    try {
      final applied = await VpnPlatformService.setLogEnabled(enabled);
      if (!mounted) return;
      setState(() => _logEnabled = applied);
    } finally {
      if (mounted) {
        setState(() => _changingLogSetting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0D1A),
        foregroundColor: Colors.white,
        title: const Text(
          'Debug Logs',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          // Auto-scroll toggle
          IconButton(
            icon: Icon(
              _autoScroll
                  ? Icons.vertical_align_bottom
                  : Icons.pause_circle_outline,
              color: _autoScroll ? const Color(0xFF4A9EFF) : Colors.white38,
            ),
            tooltip: _autoScroll ? 'Auto-scroll ON' : 'Auto-scroll OFF',
            onPressed: () => setState(() => _autoScroll = !_autoScroll),
          ),
          IconButton(
            icon: const Icon(Icons.copy_outlined, color: Colors.white60),
            tooltip: 'Copy all',
            onPressed: _copyToClipboard,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white60),
            tooltip: 'Clear log file',
            onPressed: _clearLogs,
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF4A9EFF)),
            )
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF121226),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                    child: SwitchListTile(
                      value: _logEnabled,
                      onChanged: _changingLogSetting ? null : _setLogEnabled,
                      activeThumbColor: const Color(0xFF4A9EFF),
                      activeTrackColor:
                          const Color(0xFF4A9EFF).withValues(alpha: 0.45),
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text(
                        'Capture debug logs',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      subtitle: Text(
                        _vpnRunning
                            ? 'Connected now. Change is locked until disconnect.'
                            : 'Set before connect. Default OFF for performance.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0A14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                      ),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          // Disable auto-scroll when user scrolls up manually
                          if (n is ScrollUpdateNotification &&
                              n.scrollDelta! < -10) {
                            if (_autoScroll) {
                              setState(() => _autoScroll = false);
                            }
                          }
                          return false;
                        },
                        child: ListView(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.all(12),
                          children: [
                            SelectableText(
                              _logs,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Color(0xFFB0BEC5),
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
