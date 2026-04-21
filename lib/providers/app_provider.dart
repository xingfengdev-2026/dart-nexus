import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/node.dart';
import '../services/vpn_channel.dart';

class AppProvider extends ChangeNotifier {
  static const _nodesKey = 'nodes';
  static const _selectedKey = 'selected_node_id';
  static const _globalModeKey = 'global_mode';

  final _uuid = const Uuid();

  List<Node> _nodes = [];
  String? _selectedNodeId;
  VpnStatus _status = VpnStatus.disconnected;
  GlobalMode _globalMode = GlobalMode.proxy;
  String? _errorMessage;

  List<Node> get nodes => List.unmodifiable(_nodes);
  VpnStatus get status => _status;
  GlobalMode get globalMode => _globalMode;
  String? get errorMessage => _errorMessage;

  Node? get selectedNode {
    if (_selectedNodeId == null) return null;
    try {
      return _nodes.firstWhere((n) => n.id == _selectedNodeId);
    } catch (_) {
      return _nodes.isNotEmpty ? _nodes.first : null;
    }
  }

  bool get isConnected =>
      _status == VpnStatus.connected || _status == VpnStatus.unavailable;
  bool get isBusy =>
      _status == VpnStatus.connecting || _status == VpnStatus.disconnecting;

  AppProvider() {
    _init();
  }

  Future<void> _init() async {
    await _loadFromPrefs();
    // Sync initial status from the native service
    try {
      final running = await VpnPlatformService.isRunning();
      _status = running ? VpnStatus.connected : VpnStatus.disconnected;
    } catch (_) {
      _status = VpnStatus.disconnected;
    }
    notifyListeners();

    // Listen to native status broadcasts
    VpnPlatformService.statusStream.listen((s) {
      _status = s;
      if (s == VpnStatus.error) {
        _errorMessage = 'Connection failed. Please check server settings.';
      } else if (s == VpnStatus.unavailable) {
        _errorMessage = 'Server unreachable. Retrying in background…';
      } else {
        _errorMessage = null;
      }
      notifyListeners();
    });
  }

  // ── Persistence ──────────────────────────────────────────────────────────

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_nodesKey) ?? [];
    _nodes = raw
        .map((s) => Node.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
    _selectedNodeId = prefs.getString(_selectedKey);
    _globalMode = GlobalModeLabel.parse(prefs.getString(_globalModeKey));
    notifyListeners();
  }

  Future<void> _saveNodes() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _nodesKey, _nodes.map((n) => jsonEncode(n.toJson())).toList());
  }

  Future<void> _saveSelectedId() async {
    final prefs = await SharedPreferences.getInstance();
    if (_selectedNodeId != null) {
      await prefs.setString(_selectedKey, _selectedNodeId!);
    } else {
      await prefs.remove(_selectedKey);
    }
  }

  Future<void> _saveGlobalMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_globalModeKey, _globalMode.key);
  }

  // ── Node management ───────────────────────────────────────────────────────

  Future<void> addNode(Node node) async {
    _nodes.add(node);
    if (_nodes.length == 1) _selectedNodeId = node.id;
    await _saveNodes();
    await _saveSelectedId();
    notifyListeners();
  }

  Future<void> updateNode(Node updated) async {
    final idx = _nodes.indexWhere((n) => n.id == updated.id);
    if (idx != -1) {
      _nodes[idx] = updated;
      await _saveNodes();
      notifyListeners();
    }
  }

  Future<void> deleteNode(String id) async {
    _nodes.removeWhere((n) => n.id == id);
    if (_selectedNodeId == id) {
      _selectedNodeId = _nodes.isNotEmpty ? _nodes.first.id : null;
      await _saveSelectedId();
    }
    await _saveNodes();
    notifyListeners();
  }

  void selectNode(String id) {
    _selectedNodeId = id;
    _saveSelectedId();
    notifyListeners();
  }

  Future<void> setGlobalMode(GlobalMode mode) async {
    if (_globalMode == mode) return;
    _globalMode = mode;
    await _saveGlobalMode();
    notifyListeners();
  }

  Node createEmptyNode() => Node(
        id: _uuid.v4(),
        name: '',
        address: '',
        password: '',
      );

  Future<Node> importNodeFromShareLink(String link) async {
    final node = Node.fromShareLink(link, id: _uuid.v4());
    _nodes.add(node);
    _selectedNodeId = node.id;
    await _saveNodes();
    await _saveSelectedId();
    notifyListeners();
    return node;
  }

  // ── VPN control ───────────────────────────────────────────────────────────

  Future<void> connect() async {
    final node = selectedNode;
    if (node == null) {
      _errorMessage = 'Please select a server node first.';
      notifyListeners();
      return;
    }
    if (isBusy || isConnected) return;

    _status = VpnStatus.connecting;
    _errorMessage = null;
    notifyListeners();

    try {
      await VpnPlatformService.start(node, mode: _globalMode);
      // Status will be updated via the event channel
    } catch (e) {
      _status = VpnStatus.error;
      _errorMessage =
          e.toString().replaceFirst('PlatformException(', '').split(',').first;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    if (_status == VpnStatus.disconnected) return;
    _status = VpnStatus.disconnecting;
    notifyListeners();
    try {
      await VpnPlatformService.stop();
    } catch (_) {
      _status = VpnStatus.disconnected;
      notifyListeners();
    }
  }
}
