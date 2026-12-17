import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/models/trace_stats.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/services/action_executor.dart';
import '../../core/theme/trace_theme.dart';
import '../draw_pad/sandbox_screen.dart';
import '../draw_pad/widgets/trace_thumbnail.dart';
import 'trace_editor_screen.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _filter = 'all'; // all, flows, pinned

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tracesAsync = ref.watch(tracesProvider);
    final tc = context.traceColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Traces'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
              ),
              onPressed: () => GestureSandboxScreen.open(context),
              icon: Icon(
                Icons.science_rounded,
                size: TraceTheme.iconSm,
                color: tc.accent,
              ),
              label: const Text('Sandbox', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search Traces, apps, or Flows...',
                prefixIcon: Icon(Icons.search_rounded, color: tc.textMuted),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 40,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: tc.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tc.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _FilterChip(
                      label: 'All',
                      selected: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                  ),
                  Expanded(
                    child: _FilterChip(
                      label: 'Flows',
                      selected: _filter == 'flows',
                      onTap: () => setState(() => _filter = 'flows'),
                    ),
                  ),
                  Expanded(
                    child: _FilterChip(
                      label: 'Pinned',
                      selected: _filter == 'pinned',
                      onTap: () => setState(() => _filter = 'pinned'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: tracesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (items) {
                final filtered = items.where((g) {
                  if (_filter == 'flows' && !g.isFlow) return false;
                  if (_filter == 'pinned' && !g.isPinned) return false;
                  if (_query.isNotEmpty) {
                    final flowHay = g.flowSteps
                        .map((s) => '${s.action.label} ${s.action.target}')
                        .join(' ');
                    final hay =
                        '${g.name} ${g.action.label} ${g.action.target} $flowHay'
                            .toLowerCase();
                    return hay.contains(_query);
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: tc.accentSoft,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              Icons.gesture_rounded,
                              size: 28,
                              color: tc.accent,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'No matching Traces yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _query.isNotEmpty
                                ? 'Try a different keyword or clear the search filter.'
                                : 'Draw a symbol and bind it to an app, URL, or Flow.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const TraceEditorScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create Trace'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return _TraceCard(
                      item: item,
                      onEdit: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TraceEditorScreen(existing: item),
                          ),
                        );
                      },
                      onRun: () async {
                        final res = await ActionExecutor.executeItem(item);
                        await ref
                            .read(tracesProvider.notifier)
                            .incrementLaunch(item.id);
                        await ref.read(statsProvider.notifier).record(
                              TraceLaunchRecord(
                                traceId: item.id,
                                traceName: item.name,
                                confidence: 1.0,
                                timestamp: DateTime.now(),
                              ),
                            );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(res.message)),
                          );
                        }
                      },
                      onTogglePin: () {
                        ref.read(tracesProvider.notifier).upsertTrace(
                              item.copyWith(isPinned: !item.isPinned),
                            );
                      },
                      onDelete: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete Trace?'),
                            content: Text(
                              'Remove "${item.name}" from your library? This cannot be undone.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: tc.danger,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) {
                          await ref
                              .read(tracesProvider.notifier)
                              .deleteTrace(item.id);
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const TraceEditorScreen()),
          );
        },
        icon: const Icon(Icons.draw_rounded),
        label: const Text('New Trace'),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tc.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: selected ? Border.all(color: tc.border) : null,
            boxShadow: selected ? TraceTheme.cardShadow(context) : const [],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? tc.textPrimary : tc.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TraceCard extends StatefulWidget {
  const _TraceCard({
    required this.item,
    required this.onEdit,
    required this.onRun,
    required this.onTogglePin,
    required this.onDelete,
  });

  final TraceItem item;
  final VoidCallback onEdit;
  final VoidCallback onRun;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  State<_TraceCard> createState() => _TraceCardState();
}

class _TraceCardState extends State<_TraceCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final tc = context.traceColors;
    final ink = TraceTheme.adaptiveInk(context, item.color);
    final disableMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return AnimatedScale(
      scale: (_pressed && !disableMotion) ? 0.985 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
          onTap: widget.onEdit,
          onHighlightChanged: (v) {
            if (_pressed != v) setState(() => _pressed = v);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: tc.surfaceElevated,
                    borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
                    border: Border.all(color: ink.withValues(alpha: 0.28)),
                  ),
                  child: item.samples.isNotEmpty
                      ? Center(
                          child: TraceThumbnail(
                            strokes: item.samples.first,
                            color: ink,
                            size: 38,
                          ),
                        )
                      : Icon(Icons.gesture_rounded, color: ink),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (item.isFlow) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: tc.accentSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'FLOW • ${item.flowSteps.length}',
                                style: TraceTheme.tabular(
                                  TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: tc.onAccentSoft,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.action.label.isNotEmpty
                            ? item.action.label
                            : item.action.target,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: tc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.samples.length} sample${item.samples.length == 1 ? '' : 's'} • ${item.launchCount} launches',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontSize: 11.5,
                            color: tc.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: item.isPinned ? 'Unpin' : 'Pin to Draw Pad',
                  onPressed: widget.onTogglePin,
                  iconSize: TraceTheme.iconChevron,
                  icon: Icon(
                    item.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    color: item.isPinned ? ink : tc.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Test Run',
                  onPressed: widget.onRun,
                  iconSize: TraceTheme.iconBar,
                  icon: Icon(
                    Icons.play_arrow_rounded,
                    color: tc.textPrimary,
                  ),
                ),
              PopupMenuButton<String>(
                iconSize: TraceTheme.iconChevron,
                iconColor: tc.textSecondary,
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (v) {
                  if (v == 'edit') widget.onEdit();
                  if (v == 'delete') widget.onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
