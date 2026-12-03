import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../models/fleet/expiry_status.dart';
import '../sort_options.dart';
import '../status_style.dart';

/// The expiry state of a document or licence as a coloured pill.
class ExpiryBadge extends StatelessWidget {
  const ExpiryBadge({
    super.key,
    required this.status,
    required this.daysRemaining,
    required this.date,
  });

  final ExpiryStatus status;
  final int? daysRemaining;
  final DateTime? date;

  @override
  Widget build(BuildContext context) => StatusPill(
    label: expiryLabel(status, daysRemaining, date),
    color: expiryColor(status),
  );
}

/// One record in a list: a coloured edge, a title with detail lines, badges
/// and actions. It stacks on narrow screens and sits in one row on wide ones.
class RecordRow extends StatelessWidget {
  const RecordRow({
    super.key,
    required this.accent,
    required this.title,
    required this.details,
    this.badges = const [],
    this.actions = const [],
    this.onTap,
    this.semanticsLabel,
  });

  final Color accent;
  final String title;
  final List<String> details;
  final List<Widget> badges;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        for (final line in details)
          if (line.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(line, style: muted),
            ),
      ],
    );
    final badgeWrap = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: badges,
    );
    final actionRow = Wrap(
      spacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );

    return Semantics(
      container: true,
      label:
          semanticsLabel ??
          '$title. ${details.where((d) => d.isNotEmpty).join('. ')}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accent, width: 4)),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 4,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 760) {
                return Row(
                  children: [
                    Expanded(flex: 5, child: info),
                    if (badges.isNotEmpty) Expanded(flex: 4, child: badgeWrap),
                    if (actions.isNotEmpty)
                      Align(alignment: Alignment.centerRight, child: actionRow),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  info,
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    badgeWrap,
                  ],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Align(alignment: Alignment.centerRight, child: actionRow),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A card that holds a list of [RecordRow]s separated by dividers.
class RecordList extends StatelessWidget {
  const RecordList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          rows[i],
        ],
      ],
    ),
  );
}

/// "Showing 21–40 of 53" with previous/next buttons.
class PagerBar extends StatelessWidget {
  const PagerBar({
    super.key,
    required this.page,
    required this.pageSize,
    required this.shown,
    required this.total,
    required this.hasPrevious,
    required this.hasNext,
    required this.onPrevious,
    required this.onNext,
    this.noun = 'items',
  });

  final int page;
  final int pageSize;
  final int shown;
  final int total;
  final bool hasPrevious;
  final bool hasNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final String noun;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = total == 0 ? 0 : page * pageSize + 1;
    final last = page * pageSize + shown;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                total == 0
                    ? 'No $noun'
                    : 'Showing $first–$last of $total $noun',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: hasPrevious ? onPrevious : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: hasNext ? onNext : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// A search field that waits for a pause in typing before calling [onChanged],
/// so every keystroke does not hit the server.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.label,
    required this.hint,
    required this.onChanged,
    this.initialText = '',
    this.debounce = const Duration(milliseconds: 350),
  });

  final String label;
  final String hint;
  final ValueChanged<String> onChanged;
  final String initialText;
  final Duration debounce;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, () => widget.onChanged(value));
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    onChanged: _changed,
    decoration: InputDecoration(
      labelText: widget.label,
      hintText: widget.hint,
      prefixIcon: const Icon(Icons.search),
      isDense: true,
    ),
  );
}

/// A drop-down filter with an "All …" first option.
class FilterDropdown<T> extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.label,
    required this.allLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String allLabel;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T?>(
    key: ValueKey('$label-$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label, isDense: true),
    items: [
      DropdownMenuItem<T?>(value: null, child: Text(allLabel)),
      for (final e in options.entries)
        DropdownMenuItem<T?>(value: e.key, child: Text(e.value)),
    ],
    onChanged: onChanged,
  );
}

/// "Sort by" drop-down. Unlike a filter it always has a value.
class SortDropdown extends StatelessWidget {
  const SortDropdown({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<SortOption> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey('sort-$value'),
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Sort by',
      isDense: true,
      prefixIcon: Icon(Icons.sort),
    ),
    items: [
      for (final o in options)
        DropdownMenuItem(value: o.value, child: Text(o.label)),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

/// Lays a search box and filters out in a responsive row.
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900
          ? 4
          : constraints.maxWidth >= 600
          ? 2
          : 1;
      final width =
          (constraints.maxWidth - AppSpacing.md * (columns - 1)) / columns;
      return Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.md - 4,
        children: [for (final c in children) SizedBox(width: width, child: c)],
      );
    },
  );
}

/// A compact figure with a label, optionally tappable, with a tone colour.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.caption,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: onTap != null,
      label: '$label: $value${caption == null ? '' : ', $caption'}',
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: theme.textTheme.headlineSmall),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (caption != null)
                        Text(
                          caption!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
