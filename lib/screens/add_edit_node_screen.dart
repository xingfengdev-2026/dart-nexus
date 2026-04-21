import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/node.dart';
import '../providers/app_provider.dart';

class AddEditNodeScreen extends StatefulWidget {
  final Node node;
  final bool isEditing;

  const AddEditNodeScreen({
    super.key,
    required this.node,
    this.isEditing = false,
  });

  @override
  State<AddEditNodeScreen> createState() => _AddEditNodeScreenState();
}

class _AddEditNodeScreenState extends State<AddEditNodeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _password;
  late String _cipher;
  late String _protocol;
  late int _connections;
  late int _maxStreams;
  bool _obscure = true;

  static const _cipherOptions = [
    'chacha20-poly1305',
    'aes-256-gcm',
    'aes-128-gcm',
  ];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.node.name);
    _address = TextEditingController(text: widget.node.address);
    _password = TextEditingController(text: widget.node.password);
    _cipher = widget.node.cipher;
    _protocol = widget.node.protocol;
    _connections = widget.node.connections;
    _maxStreams = widget.node.maxStreams;
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muxEnabled = _protocol == 'mux';
    final grpcEnabled = _protocol == 'grpc';
    final connEnabled = muxEnabled || grpcEnabled;
    final streamEnabled = muxEnabled || grpcEnabled;
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Node' : 'Add Node'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _save,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF4A9EFF),
                backgroundColor: const Color(0xFF4A9EFF).withValues(alpha: 0.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: const Text('Save',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _Section(
              title: 'Basic',
              icon: Icons.settings_input_antenna,
              children: [
                _buildField(
                  controller: _name,
                  label: 'Name',
                  hint: 'My Server (optional)',
                  icon: Icons.label_outline,
                ),
                const SizedBox(height: 14),
                _buildField(
                  controller: _address,
                  label: 'Address',
                  hint: 'host:port',
                  icon: Icons.language,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (!v.contains(':')) return 'Format: host:port';
                    return null;
                  },
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 14),
                _buildField(
                  controller: _password,
                  label: 'Pre-Shared Key',
                  hint: 'Base64-encoded PSK',
                  icon: Icons.key_outlined,
                  obscure: _obscure,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  suffix: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.white38,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              title: 'Advanced',
              icon: Icons.tune,
              children: [
                _buildProtocolDropdown(),
                const SizedBox(height: 16),
                _buildDivider(),
                const SizedBox(height: 16),
                _buildDropdown(),
                const SizedBox(height: 16),
                _buildDivider(),
                const SizedBox(height: 16),
                _buildStepper(
                  label: 'Connections',
                  subtitle: connEnabled
                      ? 'Parallel TCP connections to server'
                      : 'Only used in mux/grpc mode',
                  icon: Icons.cable_outlined,
                  value: _connections,
                  min: 1,
                  max: 32,
                  enabled: connEnabled,
                  onChanged: (v) => setState(() => _connections = v),
                ),
                const SizedBox(height: 16),
                _buildDivider(),
                const SizedBox(height: 16),
                _buildStepper(
                  label: 'Max Streams',
                  subtitle: streamEnabled
                      ? 'Concurrent streams per connection'
                      : 'Only used in mux/grpc mode',
                  icon: Icons.merge_type,
                  value: _maxStreams,
                  min: 8,
                  max: 512,
                  step: 8,
                  enabled: streamEnabled,
                  onChanged: (v) => setState(() => _maxStreams = v),
                ),
              ],
            ),
            if (widget.isEditing) ...[
              const SizedBox(height: 32),
              _buildDeleteButton(),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    Widget? suffix,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      validator: validator,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.white38, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF4A9EFF), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFFF5252)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFFF5252)),
        ),
      ),
    );
  }

  Widget _buildDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.security, color: Colors.white38, size: 20),
            const SizedBox(width: 12),
            const Text('Cipher',
                style: TextStyle(color: Colors.white70, fontSize: 14)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _cipher,
                  isDense: true,
                  dropdownColor: const Color(0xFF1E1E35),
                  style: const TextStyle(
                      color: Color(0xFF4A9EFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                  icon: const Icon(Icons.expand_more,
                      color: Colors.white38, size: 18),
                  items: _cipherOptions
                      .map((e) => DropdownMenuItem(
                          value: e,
                          child: Text(e,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13))))
                      .toList(),
                  onChanged: (v) => setState(() => _cipher = v!),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProtocolDropdown() {
    return Row(
      children: [
        const Icon(Icons.route_outlined, color: Colors.white38, size: 20),
        const SizedBox(width: 12),
        const Text('Transport',
            style: TextStyle(color: Colors.white70, fontSize: 14)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _protocol,
              isDense: true,
              dropdownColor: const Color(0xFF1E1E35),
              style: const TextStyle(
                  color: Color(0xFF4A9EFF),
                  fontSize: 13,
                  fontWeight: FontWeight.w500),
              icon: const Icon(Icons.expand_more,
                  color: Colors.white38, size: 18),
              items: Node.protocols
                  .map((e) => DropdownMenuItem(
                      value: e,
                      child: Text(e,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13))))
                  .toList(),
              onChanged: (v) => setState(() => _protocol = v!),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepper({
    required String label,
    required String subtitle,
    required IconData icon,
    required int value,
    required int min,
    required int max,
    int step = 1,
    bool enabled = true,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, color: Colors.white38, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
              Text(subtitle,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.3),
                      fontSize: 11)),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              _StepBtn(
                icon: Icons.remove,
                onPressed: !enabled || value <= min
                    ? null
                    : () => onChanged(value - step),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              _StepBtn(
                icon: Icons.add,
                onPressed: !enabled || value >= max
                    ? null
                    : () => onChanged(value + step),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDivider() {
    return Divider(color: Colors.white.withValues(alpha: 0.07), height: 1);
  }

  Widget _buildDeleteButton() {
    return GestureDetector(
      onTap: _delete,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFF5252).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: const Color(0xFFFF5252).withValues(alpha: 0.2)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline, color: Color(0xFFFF5252), size: 20),
            SizedBox(width: 8),
            Text('Delete Node',
                style: TextStyle(
                    color: Color(0xFFFF5252), fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final updated = widget.node.copyWith(
      name: _name.text.trim(),
      address: _address.text.trim(),
      password: _password.text.trim(),
      cipher: _cipher,
      protocol: _protocol,
      connections: _connections,
      maxStreams: _maxStreams,
    );
    final provider = context.read<AppProvider>();
    if (widget.isEditing) {
      provider.updateNode(updated);
    } else {
      provider.addNode(updated);
    }
    Navigator.pop(context);
  }

  void _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151528),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: const Text('Delete node',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(color: Color(0xFFFF5252))),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      context.read<AppProvider>().deleteNode(widget.node.id);
      Navigator.pop(context);
    }
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  const _Section(
      {required this.title, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Icon(icon, size: 14, color: const Color(0xFF4A9EFF)),
              const SizedBox(width: 6),
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  color: Color(0xFF4A9EFF),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF151528),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      ],
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  const _StepBtn({required this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          icon,
          size: 18,
          color: onPressed == null
              ? Colors.white.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
