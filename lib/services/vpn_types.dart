enum VpnStatus {
  disconnected,
  connecting,
  connected,
  unavailable,
  disconnecting,
  error,
}

enum GlobalMode {
  proxy,
  tun,
}

extension GlobalModeLabel on GlobalMode {
  String get key => switch (this) {
        GlobalMode.proxy => 'proxy',
        GlobalMode.tun => 'tun',
      };

  String get title => switch (this) {
        GlobalMode.proxy => 'Proxy Mode',
        GlobalMode.tun => 'TUN Mode',
      };

  static GlobalMode parse(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'tun':
        return GlobalMode.tun;
      case 'proxy':
      default:
        return GlobalMode.proxy;
    }
  }
}
