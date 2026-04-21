import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../models/node.dart';
import 'vpn_types.dart';
import 'windows_runtime.dart';

export 'vpn_types.dart';

/// Thin Dart wrapper around the Android VPN MethodChannel / EventChannel.
class VpnPlatformService {
  static const _method = MethodChannel('com.nexus.route/vpn');
  static const _event = EventChannel('com.nexus.route/status');

  static Stream<VpnStatus>? _statusStream;

  /// Start VPN with the given [node].
  static Future<void> start(Node node, {required GlobalMode mode}) async {
    if (Platform.isWindows) {
      await WindowsRuntimeService.instance.start(node, mode: mode);
      return;
    }
    await _method.invokeMethod<void>('start', {'nodeJson': node.toGoJson()});
  }

  /// Stop the running VPN.
  static Future<void> stop() async {
    if (Platform.isWindows) {
      await WindowsRuntimeService.instance.stop();
      return;
    }
    await _method.invokeMethod<void>('stop');
  }

  /// Query whether the VPN is currently active.
  static Future<bool> isRunning() async {
    if (Platform.isWindows) {
      return WindowsRuntimeService.instance.isRunning();
    }
    return await _method.invokeMethod<bool>('isRunning') ?? false;
  }

  /// Fetch the last ≤512 KB of the persistent log file.
  static Future<String> getLogs() async {
    if (Platform.isWindows) {
      return WindowsRuntimeService.instance.getLogs();
    }
    return await _method.invokeMethod<String>('getLogs') ?? '';
  }

  /// Remove log file from source + reset in-memory buffer.
  static Future<void> clearLogs() async {
    if (Platform.isWindows) {
      await WindowsRuntimeService.instance.clearLogs();
      return;
    }
    await _method.invokeMethod<void>('clearLogs');
  }

  /// Enable/disable native core logs (default OFF).
  static Future<bool> setLogEnabled(bool enabled) async {
    if (Platform.isWindows) {
      return WindowsRuntimeService.instance.setLogEnabled(enabled);
    }
    return await _method
            .invokeMethod<bool>('setLogEnabled', {'enabled': enabled}) ??
        false;
  }

  /// Query current native log switch state.
  static Future<bool> isLogEnabled() async {
    if (Platform.isWindows) {
      return WindowsRuntimeService.instance.isLogEnabled();
    }
    return await _method.invokeMethod<bool>('isLogEnabled') ?? false;
  }

  /// Broadcast stream of [VpnStatus] updates from the Android service.
  static Stream<VpnStatus> get statusStream {
    if (Platform.isWindows) {
      return WindowsRuntimeService.instance.statusStream;
    }
    _statusStream ??= _event
        .receiveBroadcastStream()
        .map((raw) => _parseAndroidStatus(raw as String));
    return _statusStream!;
  }

  static VpnStatus _parseAndroidStatus(String s) {
    switch (s) {
      case 'connected':
        return VpnStatus.connected;
      case 'connecting':
        return VpnStatus.connecting;
      case 'unavailable':
        return VpnStatus.unavailable;
      case 'disconnecting':
        return VpnStatus.disconnecting;
      case 'error':
        return VpnStatus.error;
      default:
        return VpnStatus.disconnected;
    }
  }
}
