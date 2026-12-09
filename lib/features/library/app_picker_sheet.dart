import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/presets/ios_app_catalog.dart';
import '../../core/theme/trace_theme.dart';

/// Shared searchable modal picker for installed apps, used by TraceEditorScreen and FlowBuilderSheet.
class AppPickerSheet extends StatefulWidget {
  const AppPickerSheet({
    super.key,
    required this.apps,
    this.onRefresh,
  });

  final List<InstalledAppInfo> apps;
  final Future<List<InstalledAppInfo>> Function()? onRefresh;

  static Future<InstalledAppInfo?> show(
    BuildContext context, {
    required List<InstalledAppInfo> apps,
    Future<List<InstalledAppInfo>> Function()? onRefresh,
  }) {
    return showModalBottomSheet<InstalledAppInfo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppPickerSheet(apps: apps, onRefresh: onRefresh),
    );
  }

  @override
  State<AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends State<AppPickerSheet> {
  String _search = '';
  late List<InstalledAppInfo> _apps;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _apps = widget.apps;
  }

  Future<void> _handleRefresh() async {
    if (widget.onRefresh == null || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      final fresh = await widget.onRefresh!();
      if (mounted) {
        setState(() => _apps = fresh);
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Uint8List? _decodeIcon(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final filtered = _apps
        .where(
          (a) =>
              a.name.toLowerCase().contains(_search) ||
              a.identifier.toLowerCase().contains(_search),
        )
        .toList(growable: false);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollCtrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search installed apps...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) =>
                        setState(() => _search = v.trim().toLowerCase()),
                  ),
                ),
                if (widget.onRefresh != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Refresh installed apps',
                    onPressed: _refreshing ? null : _handleRefresh,
                    icon: _refreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No apps found',
                      style: TextStyle(color: tc.textSecondary),
                    ),
                  )
                : ListView.builder(
                    controller: scrollCtrl,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final app = filtered[i];
                      final iconBytes = _decodeIcon(app.iconBase64);
                      return ListTile(
                        leading: iconBytes != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  iconBytes,
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.apps_rounded),
                                ),
                              )
                            : const Icon(Icons.apps_rounded),
                        title: Text(app.name),
                        subtitle: Text(
                          app.identifier,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: tc.textMuted),
                        ),
                        onTap: () => Navigator.of(context).pop(app),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
