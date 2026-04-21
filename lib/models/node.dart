import 'dart:convert';

class Node {
  final String id;
  String name;
  String address;
  String password;
  String cipher;
  String protocol;
  int connections;
  int maxStreams;

  Node({
    required this.id,
    required this.name,
    required this.address,
    required this.password,
    this.cipher = 'chacha20-poly1305',
    this.protocol = 'grpc',
    this.connections = 8,
    this.maxStreams = 64,
  });

  static const ciphers = [
    'chacha20-poly1305',
    'aes-128-gcm',
    'aes-256-gcm',
  ];

  static const protocols = [
    'mux',
    'direct',
    'grpc',
  ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'password': password,
        'cipher': cipher,
        'protocol': protocol,
        'connections': connections,
        'max_streams': maxStreams,
      };

  factory Node.fromJson(Map<String, dynamic> j) => Node(
        id: j['id'] as String,
        name: j['name'] as String,
        address: j['address'] as String,
        password: j['password'] as String,
        cipher: j['cipher'] as String? ?? 'chacha20-poly1305',
        protocol: _parseProtocol(j['protocol'] as String?),
        connections: _parseInt(j['connections'], fallback: 16, min: 1, max: 32),
        maxStreams:
            _parseInt(j['max_streams'], fallback: 128, min: 8, max: 512),
      );

  Node copyWith({
    String? name,
    String? address,
    String? password,
    String? cipher,
    String? protocol,
    int? connections,
    int? maxStreams,
  }) =>
      Node(
        id: id,
        name: name ?? this.name,
        address: address ?? this.address,
        password: password ?? this.password,
        cipher: cipher ?? this.cipher,
        protocol: protocol ?? this.protocol,
        connections: connections ?? this.connections,
        maxStreams: maxStreams ?? this.maxStreams,
      );

  /// Serialise to JSON string for passing to the Go mobile layer.
  String toGoJson() => jsonEncode({
        'name': name,
        'address': address,
        'password': password,
        'cipher': cipher,
        'protocol': protocol,
        'connections': connections,
        'max_streams': maxStreams,
      });

  /// Encode node as a share link compatible with cc://base64(json).
  String toShareLink() {
    final payload = {
      'v': 1,
      'name': name,
      'address': address,
      'password': password,
      'cipher': cipher,
      'protocol': protocol,
      'connections': connections,
      'max_streams': maxStreams,
    };
    final encoded =
        base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', '');
    return 'cc://$encoded';
  }

  /// Parse a share link in the form cc://base64(json).
  factory Node.fromShareLink(String link, {required String id}) {
    final raw = link.trim();
    if (raw.isEmpty) {
      throw const FormatException('Empty link');
    }
    if (!raw.toLowerCase().startsWith('cc://')) {
      throw const FormatException('Only cc:// links are supported');
    }

    final encodedPart = raw.substring(5).split(RegExp(r'[#?]')).first.trim();
    if (encodedPart.isEmpty) {
      throw const FormatException('Invalid link payload');
    }

    final decoded = utf8.decode(base64.decode(_normalizeBase64(encodedPart)));
    final json = jsonDecode(decoded);
    if (json is! Map) {
      throw const FormatException('Invalid node payload');
    }

    final map = Map<String, dynamic>.from(json);
    final address = (map['address'] ?? '').toString().trim();
    final password = (map['password'] ?? '').toString().trim();
    if (address.isEmpty || !address.contains(':')) {
      throw const FormatException('Invalid or missing address');
    }
    if (password.isEmpty) {
      throw const FormatException('Missing password');
    }

    return Node(
      id: id,
      name: (map['name'] ?? '').toString(),
      address: address,
      password: password,
      cipher: (map['cipher'] ?? 'chacha20-poly1305').toString(),
      protocol: _parseProtocol(map['protocol']?.toString()),
      connections: _parseInt(map['connections'], fallback: 16, min: 1, max: 32),
      maxStreams:
          _parseInt(map['max_streams'], fallback: 128, min: 8, max: 512),
    );
  }

  static String _normalizeBase64(String input) {
    final sb = StringBuffer(input.replaceAll('-', '+').replaceAll('_', '/'));
    while (sb.length % 4 != 0) {
      sb.write('=');
    }
    return sb.toString();
  }

  static int _parseInt(dynamic value,
      {required int fallback, required int min, required int max}) {
    int parsed;
    if (value is int) {
      parsed = value;
    } else {
      parsed = int.tryParse(value?.toString() ?? '') ?? fallback;
    }
    if (parsed < min) return min;
    if (parsed > max) return max;
    return parsed;
  }

  static String _parseProtocol(String? value) {
    final v = value?.trim().toLowerCase();
    if (v == 'direct') return 'direct';
    if (v == 'grpc') return 'grpc';
    return 'grpc';
  }
}
