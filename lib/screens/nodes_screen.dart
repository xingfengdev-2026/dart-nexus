import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/node.dart';
import '../providers/app_provider.dart';
import 'add_edit_node_screen.dart';

class NodesScreen extends StatelessWidget {
  const NodesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('Server Nodes'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_for_offline_outlined),
            tooltip: 'Quick Add Link',
            onPressed: () => _openImportDialog(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddNode(context),
        backgroundColor: const Color(0xFF4A9EFF),
        foregroundColor: Colors.white,
        elevation: 4,
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, _) {
          final nodes = provider.nodes;
          if (nodes.isEmpty) {
            return _buildEmpty();
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: nodes.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _NodeTile(
              node: nodes[i],
              onShare: () => _shareNode(context, nodes[i]),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.05),
            ),
            child:
                const Icon(Icons.dns_outlined, size: 40, color: Colors.white24),
          ),
          const SizedBox(height: 20),
          const Text(
            'No nodes yet',
            style: TextStyle(
                color: Colors.white54,
                fontSize: 17,
                fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap + to add your first server',
            style: TextStyle(color: Colors.white24, fontSize: 13),
          ),
        ],
      ),
    );
  }

  void _openAddNode(BuildContext context) {
    final provider = context.read<AppProvider>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddEditNodeScreen(node: provider.createEmptyNode()),
      ),
    );
  }

  Future<void> _shareNode(BuildContext context, Node node) async {
    final link = node.toShareLink();
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Share link copied: ${node.name.isEmpty ? node.address : node.name}'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openImportDialog(BuildContext context) async {
    final controller = TextEditingController();
    try {
      final clipboard = await Clipboard.getData('text/plain');
      final text = clipboard?.text?.trim();
      if (text != null && text.startsWith('cc://')) {
        controller.text = text;
        controller.selection = TextSelection.fromPosition(
          TextPosition(offset: controller.text.length),
        );
      }
    } catch (_) {
      // Keep manual input flow if clipboard access fails.
    }

    if (!context.mounted) return;
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151528),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: const Text(
          'Quick Add from cc:// Link',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'cc://... (auto-filled from clipboard)',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.04),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  BorderSide(color: Colors.white.withValues(alpha: 0.12)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF4A9EFF)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child:
                const Text('Add', style: TextStyle(color: Color(0xFF4A9EFF))),
          ),
        ],
      ),
    );
    controller.dispose();

    if (link == null || link.isEmpty) return;
    if (!context.mounted) return;

    try {
      final provider = context.read<AppProvider>();
      final node = await provider.importNodeFromShareLink(link);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Imported: ${node.name.isEmpty ? node.address : node.name}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on FormatException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import failed: ${e.message}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFFB71C1C),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Import failed'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFB71C1C),
        ),
      );
    }
  }
}

class _NodeTile extends StatelessWidget {
  final Node node;
  final VoidCallback onShare;
  const _NodeTile({required this.node, required this.onShare});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isSelected = provider.selectedNode?.id == node.id;

    return Dismissible(
      key: ValueKey(node.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(context),
      onDismissed: (_) => provider.deleteNode(node.id),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.transparent, Colors.red.shade900],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white70),
      ),
      child: _buildTileContent(context, provider, isSelected),
    );
  }

  Widget _buildTileContent(
      BuildContext context, AppProvider provider, bool isSelected) {
    return GestureDetector(
      onTap: () {
        provider.selectNode(node.id);
        Navigator.pop(context);
      },
      onLongPress: () => _openEdit(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF4A9EFF).withValues(alpha: 0.12)
              : const Color(0xFF151528),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF4A9EFF).withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.07),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Selection indicator
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? const Color(0xFF4A9EFF).withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.05),
              ),
              child: Icon(
                isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: isSelected ? const Color(0xFF4A9EFF) : Colors.white30,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            // Node info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    node.name.isEmpty ? node.address : node.name,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.87),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(Icons.language,
                          size: 11, color: Colors.white.withValues(alpha: 0.3)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          node.address,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.4),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.security,
                          size: 11, color: Colors.white.withValues(alpha: 0.3)),
                      const SizedBox(width: 4),
                      Text(
                        '${node.protocol} · ${node.cipher}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.35),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Edit button
            IconButton(
              icon: Icon(Icons.ios_share_outlined,
                  color: Colors.white.withValues(alpha: 0.25), size: 19),
              onPressed: onShare,
              tooltip: 'Share',
            ),
            IconButton(
              icon: Icon(Icons.edit_outlined,
                  color: Colors.white.withValues(alpha: 0.25), size: 19),
              onPressed: () => _openEdit(context),
              tooltip: 'Edit',
            ),
          ],
        ),
      ),
    );
  }

  void _openEdit(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddEditNodeScreen(node: node, isEditing: true),
      ),
    );
  }

  Future<bool?> _confirmDelete(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151528),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: const Text('Delete node',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: Text(
          'Remove "${node.name.isEmpty ? node.address : node.name}"?',
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6), fontSize: 14),
        ),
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
  }
}
