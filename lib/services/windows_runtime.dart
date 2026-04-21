import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../models/node.dart';
import 'vpn_types.dart';

class WindowsRuntimeService {
  WindowsRuntimeService._();

  static final WindowsRuntimeService instance = WindowsRuntimeService._();

  final StreamController<VpnStatus> _statusCtrl =
      StreamController<VpnStatus>.broadcast();
  final ListQueue<String> _logs = ListQueue<String>();

  Process? _clientProcess;
  Process? _tunProcess;
  bool _running = false;
  bool _logEnabled = false;
  GlobalMode _mode = GlobalMode.proxy;

  static const _maxLogLines = 2000;
  static const _socksAddr = '127.0.0.1:18080';
  static const _httpAddr = '127.0.0.1:1081';
  static const _tunName = 'nexus';
  static const _tunGateway = '198.18.0.1';
  static const _tunMask = '255.254.0.0';
  static const _tunDns = '1.1.1.1';

  Stream<VpnStatus> get statusStream => _statusCtrl.stream;

  Future<void> start(Node node, {required GlobalMode mode}) async {
    if (_running) {
      return;
    }
    _mode = mode;
    _emit(VpnStatus.connecting);
    _appendLog('win: starting in ${mode.title}');

    try {
      final clientBin = _resolveBinary(
        envVar: 'NEXUS_CLIENT_BIN',
        names: const ['client-windows-amd64.exe', 'client-windows-arm64.exe'],
      );
      if (clientBin == null) {
        throw Exception(
          'client binary not found. Build core first or set NEXUS_CLIENT_BIN.',
        );
      }

      final protocol = _normalizeProtocol(node.protocol);
      final effectiveConnections =
          _effectiveConnections(protocol, node.connections);
      final effectiveMaxStreams =
          _effectiveMaxStreams(protocol, node.maxStreams);

      final cfgPath = await _writeClientConfig(
        node,
        protocol: protocol,
        connections: effectiveConnections,
        maxStreams: effectiveMaxStreams,
      );
      final args = <String>[
        '-c',
        cfgPath.path,
        '-protocol',
        protocol,
        '-mux-conns',
        '$effectiveConnections',
        '-mux-streams',
        '$effectiveMaxStreams',
        '-socks5',
        _socksAddr,
        '-http',
        _httpAddr,
        '-optimistic-connect',
        '1',
        if (_logEnabled) '-debug-log',
      ];
      _appendLog(
        'win: core launch bin=${clientBin.path} protocol=$protocol conns=$effectiveConnections streams=$effectiveMaxStreams',
      );

      _clientProcess = await Process.start(
        clientBin.path,
        args,
        runInShell: false,
      );

      _attachLogs(_clientProcess!, 'core');

      final ready = await _waitPortReady(
        host: '127.0.0.1',
        port: 18080,
        timeout: const Duration(seconds: 8),
      );
      if (!ready) {
        throw Exception('core failed to open SOCKS5 on $_socksAddr');
      }

      if (mode == GlobalMode.proxy) {
        await _disableSystemProxy();
        await _enableSystemProxy();
      } else {
        final isAdmin = await _hasAdminPrivileges();
        if (!isAdmin) {
          throw Exception('TUN mode requires Run as Administrator.');
        }
        await _disableSystemProxy();
        await _startTunMode(node);
      }

      _running = true;
      _emit(VpnStatus.connected);
      _appendLog('win: started OK');
    } catch (e) {
      _appendLog('win: start failed: $e');
      await _stopInternal();
      _emit(VpnStatus.error);
      rethrow;
    }
  }

  Future<void> stop() async {
    if (!_running && _clientProcess == null && _tunProcess == null) {
      _emit(VpnStatus.disconnected);
      return;
    }
    _emit(VpnStatus.disconnecting);
    await _stopInternal();
    _emit(VpnStatus.disconnected);
  }

  Future<void> _stopInternal() async {
    try {
      if (_mode == GlobalMode.proxy) {
        await _disableSystemProxy();
      } else {
        await _stopTunMode();
      }
    } catch (e) {
      _appendLog('win: stop cleanup warning: $e');
    }

    await _killProcess(_tunProcess);
    _tunProcess = null;

    await _killProcess(_clientProcess);
    _clientProcess = null;

    _running = false;
  }

  Future<bool> isRunning() async {
    return _running;
  }

  Future<String> getLogs() async {
    return _logs.isEmpty ? '' : _logs.join('\n');
  }

  Future<void> clearLogs() async {
    _logs.clear();
  }

  Future<bool> setLogEnabled(bool enabled) async {
    if (_running) {
      return _logEnabled;
    }
    _logEnabled = enabled;
    _appendLog('win: log enabled -> $enabled');
    return _logEnabled;
  }

  Future<bool> isLogEnabled() async {
    return _logEnabled;
  }

  void _emit(VpnStatus status) {
    if (!_statusCtrl.isClosed) {
      _statusCtrl.add(status);
    }
  }

  void _appendLog(String line) {
    final ts = DateTime.now().toIso8601String();
    _logs.add('$ts $line');
    while (_logs.length > _maxLogLines) {
      _logs.removeFirst();
    }
  }

  void _attachLogs(Process p, String tag) {
    p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(
          (line) => _appendLog('$tag: $line'),
          onError: (_) {},
        );
    p.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(
          (line) => _appendLog('$tag: $line'),
          onError: (_) {},
        );
    p.exitCode.then((code) {
      _appendLog('$tag: exited ($code)');
      if (_running && (p == _clientProcess || p == _tunProcess)) {
        _running = false;
        _emit(VpnStatus.error);
      }
    });
  }

  Future<void> _killProcess(Process? p) async {
    if (p == null) {
      return;
    }
    try {
      p.kill(ProcessSignal.sigterm);
      await p.exitCode.timeout(const Duration(seconds: 2));
    } catch (_) {
      p.kill(ProcessSignal.sigkill);
    }
  }

  Future<bool> _waitPortReady({
    required String host,
    required int port,
    required Duration timeout,
  }) async {
    final start = DateTime.now();
    while (DateTime.now().difference(start) < timeout) {
      try {
        final socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(milliseconds: 350),
        );
        socket.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
    return false;
  }

  Future<File> _writeClientConfig(
    Node node, {
    required String protocol,
    required int connections,
    required int maxStreams,
  }) async {
    final base = Platform.environment['LOCALAPPDATA'] ?? Directory.current.path;
    final dir = Directory('$base\\Nexus');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final cfg = File('${dir.path}\\client.windows.json');
    final obj = <String, dynamic>{
      'server': {
        'address': node.address,
        'password': node.password,
      },
      'cipher': node.cipher,
      'protocol': protocol,
      'mux': {
        'max_streams': maxStreams,
        'connections': connections,
      },
      'connection': {
        'optimistic_connect': true,
      },
      'inbound': {
        'socks5': _socksAddr,
        'http': _httpAddr,
      },
      'log_level': _logEnabled ? 'debug' : 'warn',
    };
    await cfg.writeAsString(jsonEncode(obj));
    return cfg;
  }

  String _normalizeProtocol(String protocol) {
    final p = protocol.trim().toLowerCase();
    if (p == 'grpc' || p == 'direct' || p == 'mux') {
      return p;
    }
    return 'grpc';
  }

  int _effectiveConnections(String protocol, int requested) {
    var v = requested;
    if (v <= 0) {
      v = protocol == 'grpc' ? 16 : 8;
    }
    if (protocol == 'grpc' && v < 16) {
      v = 16;
    }
    if (v > 32) {
      v = 32;
    }
    return v;
  }

  int _effectiveMaxStreams(String protocol, int requested) {
    var v = requested;
    if (v <= 0) {
      v = 64;
    }
    if (protocol == 'grpc' && v < 128) {
      v = 128;
    }
    if (v > 512) {
      v = 512;
    }
    return v;
  }

  File? _resolveBinary({
    required String envVar,
    required List<String> names,
  }) {
    final candidates = <String>[];

    final envPath = Platform.environment[envVar];
    if (envPath != null && envPath.trim().isNotEmpty) {
      candidates.add(envPath.trim());
    }

    final exeDir = File(Platform.resolvedExecutable).parent.path;
    for (final n in names) {
      candidates.add('$exeDir\\$n');
      candidates.add('$exeDir\\bin\\$n');
      candidates.add('$exeDir\\data\\$n');
      candidates.add('${Directory.current.path}\\$n');
      candidates.add('${Directory.current.path}\\bin\\$n');
      candidates.add('${Directory.current.path}\\..\\proxy\\dist\\$n');
      candidates.add('${Directory.current.path}\\proxy\\dist\\$n');
    }

    for (final c in candidates) {
      final f = File(c);
      if (f.existsSync()) {
        return f;
      }
    }
    return null;
  }

  Future<void> _enableSystemProxy() async {
    // Use a single proxy endpoint to avoid extra scheme parsing path.
    // Keep SOCKS listener for explicit tools, but WinINet itself uses HTTP.
    const proxyServer = _httpAddr;
    await _runRegAdd(
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      'ProxyEnable',
      'REG_DWORD',
      '1',
    );
    await _runRegAdd(
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      'ProxyServer',
      'REG_SZ',
      proxyServer,
    );
    await _runRegAdd(
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      'ProxyOverride',
      'REG_SZ',
      '<local>',
    );
    await _refreshWinInetSettings();
    _appendLog('win: system proxy enabled -> $proxyServer');
  }

  Future<void> _disableSystemProxy() async {
    await _runRegAdd(
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      'ProxyEnable',
      'REG_DWORD',
      '0',
    );
    await _refreshWinInetSettings();
    _appendLog('win: system proxy disabled');
  }

  Future<void> _runRegAdd(
    String key,
    String valueName,
    String valueType,
    String value,
  ) async {
    final r = await Process.run('reg', <String>[
      'add',
      key,
      '/v',
      valueName,
      '/t',
      valueType,
      '/d',
      value,
      '/f',
    ]);
    if (r.exitCode != 0) {
      throw Exception('reg add failed: ${r.stderr}');
    }
  }

  Future<void> _refreshWinInetSettings() async {
    const script = r'''
$sig='[DllImport("wininet.dll")] public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpBuffer, int dwBufferLength);'
Add-Type -MemberDefinition $sig -Name WinInet -Namespace NexusNative -ErrorAction SilentlyContinue | Out-Null
[NexusNative.WinInet]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0) | Out-Null
[NexusNative.WinInet]::InternetSetOption([IntPtr]::Zero, 37, [IntPtr]::Zero, 0) | Out-Null
''';
    final r = await Process.run(
      'powershell',
      <String>['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', script],
    );
    if (r.exitCode != 0) {
      _appendLog('win: wininet refresh warning: ${r.stderr}');
    }
  }

  Future<void> _startTunMode(Node node) async {
    final tunBin = _resolveBinary(
      envVar: 'NEXUS_TUN_BIN',
      names: const [
        'tun2socks-windows-amd64.exe',
        'tun2socks.exe',
      ],
    );
    if (tunBin == null) {
      throw Exception(
        'tun2socks binary not found. Build it and set NEXUS_TUN_BIN.',
      );
    }

    final iface = await _detectPrimaryInterfaceAlias();
    final args = <String>[
      '-device',
      'tun://$_tunName',
      '-proxy',
      'socks5://$_socksAddr',
      '-interface',
      iface,
      '-loglevel',
      _logEnabled ? 'info' : 'warn',
    ];
    _appendLog('win: tun2socks start -> ${tunBin.path} ${args.join(' ')}');

    _tunProcess = await Process.start(
      tunBin.path,
      args,
      runInShell: false,
    );
    _attachLogs(_tunProcess!, 'tun');

    await Future<void>.delayed(const Duration(seconds: 1));

    await _runNetsh(<String>[
      'interface',
      'ipv4',
      'set',
      'address',
      'name=$_tunName',
      'source=static',
      'address=$_tunGateway',
      'mask=$_tunMask',
    ]);
    await _runNetsh(<String>[
      'interface',
      'ipv4',
      'set',
      'dnsservers',
      'name=$_tunName',
      'source=static',
      'address=$_tunDns',
      'register=none',
      'validate=no',
    ]);
    await _runNetsh(<String>[
      'interface',
      'ipv4',
      'add',
      'route',
      '0.0.0.0/0',
      _tunName,
      _tunGateway,
      'metric=6',
    ]);

    // Ensure server endpoint itself is excluded from full-tunnel route.
    final serverHost = node.address.split(':').first.trim();
    final serverIp = await _resolveHost(serverHost);
    if (serverIp != null) {
      await _routeServerDirect(serverIp);
    }
  }

  Future<void> _stopTunMode() async {
    await _runNetsh(<String>[
      'interface',
      'ipv4',
      'delete',
      'route',
      '0.0.0.0/0',
      _tunName,
      _tunGateway,
    ], allowFailure: true);
  }

  Future<bool> _hasAdminPrivileges() async {
    final r = await Process.run('net', <String>['session']);
    return r.exitCode == 0;
  }

  Future<String> _detectPrimaryInterfaceAlias() async {
    const script = r'''
$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
  Sort-Object -Property RouteMetric, ifMetric |
  Select-Object -First 1 -ExpandProperty InterfaceAlias
if ($null -eq $r) { '' } else { $r }
''';
    final r = await Process.run(
      'powershell',
      <String>['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', script],
    );
    final out = (r.stdout as String).trim();
    if (r.exitCode != 0 || out.isEmpty) {
      _appendLog('win: primary interface detect failed, fallback Ethernet');
      return 'Ethernet';
    }
    return out;
  }

  Future<void> _routeServerDirect(String serverIp) async {
    final script = '''
\$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
  Sort-Object -Property RouteMetric, ifMetric |
  Select-Object -First 1
if (\$null -ne \$route) {
  \$ifIndex = \$route.InterfaceIndex
  \$nextHop = \$route.NextHop
  if ([string]::IsNullOrWhiteSpace(\$nextHop) -or \$nextHop -eq '0.0.0.0') { exit 0 }
  New-NetRoute -DestinationPrefix '$serverIp/32' -InterfaceIndex \$ifIndex -NextHop \$nextHop -RouteMetric 1 -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Out-Null
}
''';
    final r = await Process.run(
      'powershell',
      <String>['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', script],
    );
    if (r.exitCode != 0) {
      _appendLog('win: route server direct warning: ${r.stderr}');
    } else {
      _appendLog('win: added direct route for server $serverIp');
    }
  }

  Future<void> _runNetsh(
    List<String> args, {
    bool allowFailure = false,
  }) async {
    final r = await Process.run('netsh', args);
    if (r.exitCode != 0 && !allowFailure) {
      throw Exception('netsh failed: ${r.stderr}');
    }
    if (r.exitCode != 0 && allowFailure) {
      _appendLog('win: netsh warning: ${r.stderr}');
    }
  }

  Future<String?> _resolveHost(String host) async {
    final ipMatch = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
    if (ipMatch.hasMatch(host)) {
      return host;
    }
    try {
      final addrs = await InternetAddress.lookup(host);
      final ipv4 = addrs.where((a) => a.type == InternetAddressType.IPv4);
      if (ipv4.isNotEmpty) {
        return ipv4.first.address;
      }
    } catch (_) {}
    return null;
  }
}
