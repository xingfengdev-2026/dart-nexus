import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/vpn_channel.dart';
import 'logs_screen.dart';
import 'nodes_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _rotateCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _rotateCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();

    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _rotateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final status = provider.status;
        final isConnected = provider.isConnected;
        final isBusy = provider.isBusy;

        final statusColor = _statusColor(status);
        final bgColor1 = _bgColor1(status);
        final bgColor2 = _bgColor2(status);

        return Scaffold(
          backgroundColor: const Color(0xFF0D0D1A),
          body: Stack(
            children: [
              // Animated background
              AnimatedContainer(
                duration: const Duration(milliseconds: 800),
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.3),
                    radius: 1.2,
                    colors: [bgColor1, bgColor2, const Color(0xFF0D0D1A)],
                    stops: const [0.0, 0.4, 1.0],
                  ),
                ),
              ),
              // Content
              SafeArea(
                child: Column(
                  children: [
                    _buildAppBar(context),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Spacer(flex: 2),
                          // Status label
                          _StatusLabel(status: status, color: statusColor),
                          const SizedBox(height: 10),
                          _ModeChip(mode: provider.globalMode),
                          const SizedBox(height: 48),
                          // Power button
                          _PowerButton(
                            status: status,
                            color: statusColor,
                            isBusy: isBusy,
                            isConnected: isConnected,
                            pulseAnim: _pulseAnim,
                            rotateCtrl: _rotateCtrl,
                            onTap: () {
                              if (isConnected) {
                                provider.disconnect();
                              } else {
                                provider.connect();
                              }
                            },
                          ),
                          const Spacer(flex: 2),
                          // Node selector card
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: _NodeCard(provider: provider),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                    // Error bar
                    if (provider.errorMessage != null)
                      _ErrorBar(message: provider.errorMessage!),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 16),
            child: Text(
              'Nexus',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.bug_report_outlined, color: Colors.white38),
            tooltip: 'View Logs',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LogsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.tune_outlined, color: Colors.white54),
            tooltip: 'Global Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.dns_outlined, color: Colors.white60),
            tooltip: 'Manage Nodes',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NodesScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(VpnStatus s) => switch (s) {
        VpnStatus.connected => const Color(0xFF00E676),
        VpnStatus.unavailable => const Color(0xFFFF9100),
        VpnStatus.connecting ||
        VpnStatus.disconnecting =>
          const Color(0xFFFFAB40),
        VpnStatus.error => const Color(0xFFFF5252),
        _ => const Color(0xFF546E7A),
      };

  Color _bgColor1(VpnStatus s) => switch (s) {
        VpnStatus.connected => const Color(0xFF4A9EFF).withValues(alpha: 0.04),
        VpnStatus.unavailable =>
          const Color(0xFFFF9100).withValues(alpha: 0.06),
        VpnStatus.connecting ||
        VpnStatus.disconnecting =>
          const Color(0xFFFFAB40).withValues(alpha: 0.06),
        VpnStatus.error => const Color(0xFFFF5252).withValues(alpha: 0.06),
        _ => const Color(0xFF4A9EFF).withValues(alpha: 0.04),
      };

  Color _bgColor2(VpnStatus s) => switch (s) {
        VpnStatus.connected => Colors.transparent,
        _ => Colors.transparent,
      };
}

class _ModeChip extends StatelessWidget {
  final GlobalMode mode;
  const _ModeChip({required this.mode});

  @override
  Widget build(BuildContext context) {
    final color = mode == GlobalMode.proxy
        ? const Color(0xFF4A9EFF)
        : const Color(0xFF00BCD4);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        mode.title,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

// ── Status label ─────────────────────────────────────────────────────────────

class _StatusLabel extends StatelessWidget {
  final VpnStatus status;
  final Color color;
  const _StatusLabel({required this.status, required this.color});

  String get _label => switch (status) {
        VpnStatus.connected => 'CONNECTED',
        VpnStatus.unavailable => 'UNAVAILABLE',
        VpnStatus.connecting => 'CONNECTING',
        VpnStatus.disconnecting => 'DISCONNECTING',
        VpnStatus.error => 'ERROR',
        _ => 'DISCONNECTED',
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: Text(
            _label,
            key: ValueKey(_label),
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 3.0,
            ),
          ),
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: 40,
          height: 2,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      ],
    );
  }
}

// ── Power button ──────────────────────────────────────────────────────────────

class _PowerButton extends StatelessWidget {
  final VpnStatus status;
  final Color color;
  final bool isBusy;
  final bool isConnected;
  final Animation<double> pulseAnim;
  final AnimationController rotateCtrl;
  final VoidCallback onTap;

  const _PowerButton({
    required this.status,
    required this.color,
    required this.isBusy,
    required this.isConnected,
    required this.pulseAnim,
    required this.rotateCtrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isBusy ? null : onTap,
      child: SizedBox(
        width: 220,
        height: 220,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Outer glow rings
            AnimatedBuilder(
              animation: pulseAnim,
              builder: (_, __) => CustomPaint(
                size: const Size(220, 220),
                painter: _GlowRingPainter(
                  color: color,
                  progress: pulseAnim.value,
                  active: !isBusy,
                ),
              ),
            ),
            // Rotating arc (busy only)
            if (isBusy)
              AnimatedBuilder(
                animation: rotateCtrl,
                builder: (_, __) => Transform.rotate(
                  angle: rotateCtrl.value * 2 * math.pi,
                  child: CustomPaint(
                    size: const Size(170, 170),
                    painter: _ArcPainter(color: color),
                  ),
                ),
              ),
            // Button circle
            AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withValues(alpha: 0.25),
                    color.withValues(alpha: 0.08),
                  ],
                ),
                border: Border.all(
                  color: color.withValues(alpha: 0.6),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.3),
                    blurRadius: 30,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: isBusy
                  ? Center(
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: color,
                        ),
                      ),
                    )
                  : Icon(
                      Icons.power_settings_new_rounded,
                      size: 52,
                      color: color,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowRingPainter extends CustomPainter {
  final Color color;
  final double progress;
  final bool active;
  _GlowRingPainter(
      {required this.color, required this.progress, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    if (!active) return;

    // Ring 1
    _drawRing(canvas, center, 80 + progress * 8,
        color.withValues(alpha: 0.12 * progress));
    // Ring 2
    _drawRing(canvas, center, 95 + progress * 10,
        color.withValues(alpha: 0.07 * progress));
    // Ring 3
    _drawRing(canvas, center, 105 + progress * 5,
        color.withValues(alpha: 0.04 * progress));
  }

  void _drawRing(Canvas canvas, Offset center, double radius, Color c) {
    final paint = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_GlowRingPainter old) =>
      old.progress != progress || old.color != color;
}

class _ArcPainter extends CustomPainter {
  final Color color;
  _ArcPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromLTWH(0, 0, size.width, size.height),
      -math.pi / 2,
      math.pi * 1.2,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}

// ── Node card ─────────────────────────────────────────────────────────────────

class _NodeCard extends StatelessWidget {
  final AppProvider provider;
  const _NodeCard({required this.provider});

  @override
  Widget build(BuildContext context) {
    final node = provider.selectedNode;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NodesScreen()),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF151528),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: node != null
                ? const Color(0xFF4A9EFF).withValues(alpha: 0.3)
                : Colors.white.withValues(alpha: 0.08),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: node == null ? _buildEmpty() : _buildNode(node),
      ),
    );
  }

  Widget _buildEmpty() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_circle_outline,
            color: Colors.white.withValues(alpha: 0.3), size: 20),
        const SizedBox(width: 10),
        Text(
          'Select a server node',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.4),
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _buildNode(node) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF4A9EFF).withValues(alpha: 0.12),
          ),
          child: const Icon(Icons.dns_outlined,
              color: Color(0xFF4A9EFF), size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                node.name.isEmpty ? node.address : node.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                node.address,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right,
            color: Colors.white.withValues(alpha: 0.3), size: 20),
      ],
    );
  }
}

// ── Error bar ─────────────────────────────────────────────────────────────────

class _ErrorBar extends StatelessWidget {
  final String message;
  const _ErrorBar({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFB71C1C).withValues(alpha: 0.9),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white70, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
