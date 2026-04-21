import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/vpn_channel.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final running = provider.isConnected || provider.isBusy;
        final isWindows = Platform.isWindows;

        return Scaffold(
          backgroundColor: const Color(0xFF0D0D1A),
          appBar: AppBar(
            title: const Text('Settings'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF151528),
                  borderRadius: BorderRadius.circular(14),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Global Network Mode',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isWindows
                          ? 'Proxy Mode uses Windows system proxy. TUN Mode uses wintun + tun2socks.'
                          : 'Mode switching is available for Windows client.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _ModeTile(
                      mode: GlobalMode.proxy,
                      selected: provider.globalMode == GlobalMode.proxy,
                      enabled: isWindows && !running,
                      onTap: () => provider.setGlobalMode(GlobalMode.proxy),
                    ),
                    const SizedBox(height: 8),
                    _ModeTile(
                      mode: GlobalMode.tun,
                      selected: provider.globalMode == GlobalMode.tun,
                      enabled: isWindows && !running,
                      onTap: () => provider.setGlobalMode(GlobalMode.tun),
                    ),
                    if (!isWindows) ...[
                      const SizedBox(height: 12),
                      Text(
                        'This setting is ignored on Android.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 11,
                        ),
                      ),
                    ],
                    if (running) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Disconnect first to change mode.',
                        style: TextStyle(
                          color: const Color(0xFFFFAB40).withValues(alpha: 0.9),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ModeTile extends StatelessWidget {
  final GlobalMode mode;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ModeTile({
    required this.mode,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF4A9EFF).withValues(alpha: 0.16)
              : const Color(0xFF101022),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF4A9EFF).withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Icon(
              mode == GlobalMode.proxy ? Icons.language : Icons.shield_outlined,
              color: selected
                  ? const Color(0xFF4A9EFF)
                  : Colors.white.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mode.title,
                style: TextStyle(
                  color: enabled
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.35),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected
                  ? const Color(0xFF4A9EFF)
                  : Colors.white.withValues(alpha: 0.35),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
