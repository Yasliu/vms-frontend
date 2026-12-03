import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/animated_collapse.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import '../../core/network/api_exception.dart';
import '../../models/fleet/dashboard.dart';
import '../../models/vehicle.dart';
import '../fleet/async_controller.dart';
import '../fleet/fleet_services.dart';
import '../fleet/paged_controller.dart';
import '../fleet/sort_options.dart';
import '../fleet/widgets/fleet_widgets.dart';
import 'vehicle_controller.dart';
import 'vehicle_scope.dart';
import 'widgets/vehicle_visuals.dart';

class VehicleListScreen extends StatefulWidget {
  const VehicleListScreen({super.key});

  @override
  State<VehicleListScreen> createState() => _VehicleListScreenState();
}

class _VehicleListScreenState extends State<VehicleListScreen> {
  /// The app-wide vehicle cache. This screen no longer reads its rows from it
  /// (the list is paged by the server) but uses it to delete, and listens to
  /// it so a vehicle created or edited elsewhere shows up here.
  late final VehicleController _controller;
  late final FleetServices _fleet;
  late final PagedController<Vehicle> _paged;
  late final AsyncController<Dashboard> _stats;
  final _searchController = TextEditingController();
  Timer? _debounce;
  int _seenChanges = 0;

  String _query = '';
  VehicleStatus? _statusFilter;
  String? _typeFilter;
  bool? _assignedFilter;
  String _sort = vehicleSorts.first.value;

  // Rows with a delete request in flight: still shown, but busy.
  final _deleting = <int>{};
  // Rows the server has deleted and that are animating out.
  final _removing = <int>{};
  // False during the first build so existing rows use the staggered intro;
  // rows added later grow into place instead.
  bool _initialized = false;

  bool get _hasFilters =>
      _query.trim().isNotEmpty ||
      _statusFilter != null ||
      _typeFilter != null ||
      _assignedFilter != null;

  @override
  void initState() {
    super.initState();
    _controller = VehicleScope.of(context);
    _fleet = FleetScope.of(context);
    _seenChanges = _controller.changes;
    _controller.addListener(_onVehiclesChanged);
    _paged = PagedController<Vehicle>(
      (page, size) => _fleet.vehicles.list(
        query: _query,
        status: _statusFilter,
        type: _typeFilter,
        assigned: _assignedFilter,
        sort: _sort,
        page: page,
        size: size,
      ),
    )..load();
    // The counts and the type filter come from the dashboard. If it cannot be
    // loaded the list still works without them.
    _stats = AsyncController<Dashboard>(_fleet.dashboard.dashboard)..load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initialized = true;
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onVehiclesChanged);
    _debounce?.cancel();
    _searchController.dispose();
    _paged.dispose();
    _stats.dispose();
    super.dispose();
  }

  void _onVehiclesChanged() {
    if (_controller.changes == _seenChanges) return;
    _seenChanges = _controller.changes;
    _paged.load();
    _stats.load();
  }

  void _refresh() {
    _paged.load();
    _stats.load();
  }

  void _filtersChanged(VoidCallback change) {
    setState(change);
    _paged.reload();
  }

  void _queryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    // Wait for a pause in typing so every keystroke does not hit the server.
    _debounce = Timer(const Duration(milliseconds: 350), _paged.reload);
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchController.clear();
    _filtersChanged(() {
      _query = '';
      _statusFilter = null;
      _typeFilter = null;
      _assignedFilter = null;
    });
  }

  bool _isVisible(Vehicle v) => !_removing.contains(v.id);

  Future<void> _confirmDelete(Vehicle vehicle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.delete_outline,
          size: 32,
          color: Theme.of(context).colorScheme.error,
        ),
        title: const Text('Delete this vehicle?'),
        content: Text(
          '${vehicle.vehicleNumber} · ${vehicle.displayName} will be '
          'removed from the vehicle list, together with its documents, '
          'maintenance records and assignment history.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.outlined,
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton(
            label: 'Delete',
            variant: AppButtonVariant.danger,
            icon: Icons.delete_outline,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (_deleting.contains(vehicle.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    // The row stays visible (and busy) until the server confirms.
    setState(() => _deleting.add(vehicle.id));
    try {
      await _controller.delete(
        vehicle,
        beforeRemoval: () async {
          if (!mounted) return;
          setState(() => _removing.add(vehicle.id));
          // Let the row collapse before it leaves the data.
          await Future<void>.delayed(const Duration(milliseconds: 400));
        },
      );
      // Keep the row hidden until the fresh page has arrived, so it does not
      // flash back while the list is being re-read.
      _stats.load();
      await _paged.load();
      messenger.showSnackBar(
        SnackBar(content: Text('${vehicle.vehicleNumber} deleted')),
      );
    } on ApiException catch (e) {
      // After a timeout the server may have deleted it, so re-read the list
      // and say so instead of just "try again".
      if (e.kind == ApiErrorKind.timeout) _refresh();
      final message = e.kind == ApiErrorKind.timeout
          ? 'No answer from the server while deleting ${vehicle.vehicleNumber}. '
                'The list was refreshed with the latest data.'
          : 'Could not delete ${vehicle.vehicleNumber}. ${e.message}';
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: errorColor,
          // Errors need more reading time than the default 4 seconds.
          duration: const Duration(seconds: 7),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _deleting.remove(vehicle.id);
          _removing.remove(vehicle.id);
        });
      }
    }
  }

  void _open(Vehicle vehicle) {
    Navigator.of(context)
        .pushNamed(AppRoutes.vehicleDetail, arguments: vehicle);
  }

  void _edit(Vehicle vehicle) {
    Navigator.of(context).pushNamed(AppRoutes.vehicleEdit, arguments: vehicle);
  }

  void _register() => Navigator.of(context).pushNamed(AppRoutes.vehicleNew);

  String _resultsLabel(int visible) {
    if (_paged.totalPages <= 1) {
      return 'Showing $visible of ${_paged.totalElements} vehicles';
    }
    return 'Page ${_paged.page + 1} of ${_paged.totalPages} · '
        '${_paged.totalElements} vehicles';
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return ListenableBuilder(
      listenable: Listenable.merge([_paged, _stats]),
      builder: (context, _) {
        final items = _paged.items;
        final visibleCount = items.where(_isVisible).length;
        final phase = _paged.phase;
        final stats = _stats.data?.vehicles;
        final types = (_stats.data?.vehiclesByType.keys.toList() ?? <String>[])
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

        return ListView(
          padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
          children: [
            FadeSlideIn(
              child: PageHeader(
                title: 'Vehicles',
                subtitle: 'Manage and monitor your fleet',
                action: AppButton(
                  label: width < 600 ? 'Add' : 'Register vehicle',
                  icon: Icons.add,
                  onPressed: _register,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (phase == LoadPhase.loading)
              const _LoadingState()
            else if (phase == LoadPhase.failed)
              _ErrorState(
                message: _paged.error ?? 'Something went wrong.',
                onRetry: _paged.load,
              )
            else ...[
              if (_paged.error != null) ...[
                _RefreshErrorBanner(
                  message: _paged.error!,
                  onRetry: _paged.load,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (stats != null) ...[
                _StatsRow(stats: stats),
                const SizedBox(height: AppSpacing.lg),
              ],
              FadeSlideIn(
                delay: const Duration(milliseconds: 250),
                child: _Filters(
                  controller: _searchController,
                  selected: _statusFilter,
                  onQueryChanged: _queryChanged,
                  onStatusChanged: (value) =>
                      _filtersChanged(() => _statusFilter = value),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilterBar(
                children: [
                  if (types.isNotEmpty)
                    FilterDropdown<String>(
                      label: 'Type',
                      allLabel: 'All types',
                      value: types.contains(_typeFilter) ? _typeFilter : null,
                      options: {for (final t in types) t: t},
                      onChanged: (v) => _filtersChanged(() => _typeFilter = v),
                    ),
                  FilterDropdown<bool>(
                    label: 'Driver',
                    allLabel: 'With or without a driver',
                    value: _assignedFilter,
                    options: const {true: 'Has a driver', false: 'No driver'},
                    onChanged: (v) =>
                        _filtersChanged(() => _assignedFilter = v),
                  ),
                  SortDropdown(
                    options: vehicleSorts,
                    value: _sort,
                    onChanged: (v) => _filtersChanged(() => _sort = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              _ResultsBar(
                label: _resultsLabel(visibleCount),
                showClear: _hasFilters,
                onClear: _clearFilters,
                isRefreshing: _paged.isRefreshing,
                onRefresh: _refresh,
              ),
              const SizedBox(height: AppSpacing.sm),
              _VehicleTable(
                vehicles: items,
                isVisible: _isVisible,
                deleting: _deleting,
                animateIn: _initialized,
                hasVehicles: _hasFilters || items.isNotEmpty,
                onOpen: _open,
                onEdit: _edit,
                onDelete: _confirmDelete,
                onClearFilters: _clearFilters,
                onRegister: _register,
              ),
              if (_paged.totalPages > 1)
                PagerBar(
                  page: _paged.page,
                  pageSize: _paged.pageSize,
                  shown: items.length,
                  total: _paged.totalElements,
                  hasPrevious: _paged.hasPrevious,
                  hasNext: _paged.hasNext,
                  onPrevious: _paged.previous,
                  onNext: _paged.next,
                  noun: 'vehicles',
                ),
            ],
          ],
        );
      },
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.xxl,
          horizontal: AppSpacing.lg,
        ),
        child: Center(
          child: Semantics(
            liveRegion: true,
            label: 'Loading vehicles',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Loading vehicles…', style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.xxl,
          horizontal: AppSpacing.lg,
        ),
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cloud_off_outlined,
                    size: 40,
                    color: scheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Could not load vehicles',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Try again',
                  icon: Icons.refresh,
                  onPressed: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RefreshErrorBanner extends StatelessWidget {
  const _RefreshErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: AppSpacing.sm + 4),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Could not refresh the list. $message Showing the last '
                'loaded data.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final DashboardVehicles stats;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (
        'Total vehicles',
        stats.total,
        Icons.directions_car_outlined,
        AppColors.navy,
      ),
      (
        'Active',
        stats.active,
        Icons.check_circle_outline,
        vehicleStatusColor(VehicleStatus.active),
      ),
      (
        'Inactive',
        stats.inactive,
        Icons.pause_circle_outline,
        vehicleStatusColor(VehicleStatus.inactive),
      ),
      (
        'Maintenance',
        stats.underMaintenance,
        Icons.build_outlined,
        vehicleStatusColor(VehicleStatus.maintenance),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.md;
        final columns = constraints.maxWidth >= 800 ? 4 : 2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < tiles.length; i++)
              FadeSlideIn(
                delay: Duration(milliseconds: 80 * (i + 1)),
                child: SizedBox(
                  width: width,
                  child: _StatCard(
                    label: tiles[i].$1,
                    value: tiles[i].$2,
                    icon: tiles[i].$3,
                    color: tiles[i].$4,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatefulWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        offset: _hovered ? const Offset(0, -0.04) : Offset.zero,
        child: Semantics(
          label: '${widget.label}: ${widget.value}',
          excludeSemantics: true,
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(narrow ? AppSpacing.md : 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(widget.icon, color: widget.color),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: widget.value),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) => Text(
                            '$value',
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                        Text(
                          widget.label,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.controller,
    required this.selected,
    required this.onQueryChanged,
    required this.onStatusChanged,
  });

  final TextEditingController controller;
  final VehicleStatus? selected;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<VehicleStatus?> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.md - 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: math.min(340, constraints.maxWidth),
            child: TextField(
              controller: controller,
              onChanged: onQueryChanged,
              decoration: const InputDecoration(
                labelText: 'Search vehicles',
                hintText: 'Number, company, brand, model or type',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: selected == null,
                onSelected: (_) => onStatusChanged(null),
              ),
              for (final status in VehicleStatus.values)
                ChoiceChip(
                  label: Text(status.label),
                  selected: selected == status,
                  onSelected: (_) => onStatusChanged(status),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultsBar extends StatelessWidget {
  const _ResultsBar({
    required this.label,
    required this.showClear,
    required this.onClear,
    required this.isRefreshing,
    required this.onRefresh,
  });

  final String label;
  final bool showClear;
  final VoidCallback onClear;
  final bool isRefreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Align(
                key: ValueKey(label),
                alignment: Alignment.centerLeft,
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            child: showClear
                ? TextButton.icon(
                    key: const ValueKey('clear'),
                    onPressed: onClear,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text('Clear filters'),
                  )
                : const SizedBox.shrink(key: ValueKey('none')),
          ),
          isRefreshing
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.sm + 4),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  tooltip: 'Refresh list',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.hasVehicles,
    required this.onClearFilters,
    required this.onRegister,
  });

  final bool hasVehicles;
  final VoidCallback onClearFilters;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Padding(
        key: ValueKey(hasVehicles),
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.xxl,
          horizontal: AppSpacing.lg,
        ),
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: AppColors.navyTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasVehicles
                        ? Icons.search_off
                        : Icons.directions_car_outlined,
                    size: 40,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  hasVehicles
                      ? 'No vehicles match your search'
                      : 'No vehicles registered yet',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Text(
                    hasVehicles
                        ? 'Try a different search term or clear the filters '
                              'to see every vehicle.'
                        : 'Register your first vehicle to start managing '
                              'your fleet.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                hasVehicles
                    ? AppButton(
                        label: 'Clear filters',
                        icon: Icons.filter_alt_off_outlined,
                        variant: AppButtonVariant.outlined,
                        onPressed: onClearFilters,
                      )
                    : AppButton(
                        label: 'Register vehicle',
                        icon: Icons.add,
                        onPressed: onRegister,
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _TableLayout { full, medium, compact }

_TableLayout _layoutFor(double width) {
  if (width >= 980) return _TableLayout.full;
  if (width >= 620) return _TableLayout.medium;
  return _TableLayout.compact;
}

double _actionsWidth(_TableLayout layout) =>
    layout == _TableLayout.full ? 300 : 144;

class _VehicleTable extends StatelessWidget {
  const _VehicleTable({
    required this.vehicles,
    required this.isVisible,
    required this.deleting,
    required this.animateIn,
    required this.hasVehicles,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    required this.onClearFilters,
    required this.onRegister,
  });

  final List<Vehicle> vehicles;
  final bool Function(Vehicle) isVisible;
  final Set<int> deleting;
  final bool animateIn;
  final bool hasVehicles;
  final ValueChanged<Vehicle> onOpen;
  final ValueChanged<Vehicle> onEdit;
  final ValueChanged<Vehicle> onDelete;
  final VoidCallback onClearFilters;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final layout = _layoutFor(constraints.maxWidth);
          var visibleCount = 0;
          final rows = <Widget>[];

          for (var i = 0; i < vehicles.length; i++) {
            final vehicle = vehicles[i];
            final visible = isVisible(vehicle);
            final showDivider = visible && visibleCount > 0;
            if (visible) visibleCount++;

            rows.add(
              AnimatedCollapse(
                key: ValueKey(vehicle.id),
                visible: visible,
                animateIn: animateIn,
                child: Column(
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: showDivider ? 1 : 0,
                      child: const Divider(),
                    ),
                    FadeSlideIn(
                      delay: animateIn
                          ? Duration.zero
                          : Duration(milliseconds: 40 * math.min(i, 8)),
                      offset: const Offset(0.03, 0),
                      child: _VehicleRow(
                        vehicle: vehicle,
                        layout: layout,
                        busy: deleting.contains(vehicle.id),
                        onOpen: () => onOpen(vehicle),
                        onEdit: () => onEdit(vehicle),
                        onDelete: () => onDelete(vehicle),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            children: [
              if (layout != _TableLayout.compact) ...[
                _HeaderRow(layout: layout),
                const Divider(),
              ],
              ...rows,
              AnimatedCollapse(
                visible: visibleCount == 0,
                child: _EmptyState(
                  hasVehicles: hasVehicles,
                  onClearFilters: onClearFilters,
                  onRegister: onRegister,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Column proportions shared by the header and the rows.
const _numberFlex = 3;
const _companyFlex = 3;
const _typeFlex = 2;
const _brandFlex = 2;
const _modelFlex = 2;
const _statusFlex = 4;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.layout});

  final _TableLayout layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
    );
    Widget cell(String text, int flex) => Expanded(
      flex: flex,
      child: Text(text.toUpperCase(), style: style),
    );
    final full = layout == _TableLayout.full;

    return Container(
      color: AppColors.tableHeader,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg + 4,
        AppSpacing.md - 2,
        AppSpacing.lg,
        AppSpacing.md - 2,
      ),
      child: ExcludeSemantics(
        child: Row(
          children: [
            cell('Vehicle number', _numberFlex),
            if (full) ...[
              cell('Company', _companyFlex),
              cell('Type', _typeFlex),
              cell('Brand', _brandFlex),
              cell('Model', _modelFlex),
            ] else ...[
              cell('Vehicle', _brandFlex + _modelFlex + _companyFlex),
            ],
            cell('Status', _statusFlex),
            SizedBox(width: _actionsWidth(layout)),
          ],
        ),
      ),
    );
  }
}

class _VehicleRow extends StatefulWidget {
  const _VehicleRow({
    required this.vehicle,
    required this.layout,
    required this.busy,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final Vehicle vehicle;
  final _TableLayout layout;

  /// A delete request for this row is in flight.
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_VehicleRow> createState() => _VehicleRowState();
}

class _VehicleRowState extends State<_VehicleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final v = widget.vehicle;
    final layout = widget.layout;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    final typeLabel = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(vehicleTypeIcon(v.type), size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: Text(v.type, overflow: TextOverflow.ellipsis)),
      ],
    );

    final Widget actions;
    if (widget.busy) {
      actions = Semantics(
        liveRegion: true,
        label: 'Deleting ${v.vehicleNumber}',
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.error,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Deleting…',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (layout == _TableLayout.full || layout == _TableLayout.compact) {
      // A Wrap, not a Row: on a phone three labelled buttons do not fit on one line.
      actions = Wrap(
        alignment: WrapAlignment.end,
        spacing: AppSpacing.xs,
        children: [
          TextButton.icon(
            onPressed: widget.onOpen,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Details'),
          ),
          TextButton.icon(
            onPressed: widget.onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit'),
          ),
          TextButton.icon(
            onPressed: widget.onDelete,
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete'),
          ),
        ],
      );
    } else {
      actions = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Details of ${v.vehicleNumber}',
            onPressed: widget.onOpen,
            icon: const Icon(Icons.open_in_new),
          ),
          IconButton(
            tooltip: 'Edit ${v.vehicleNumber}',
            onPressed: widget.onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete ${v.vehicleNumber}',
            onPressed: widget.onDelete,
            color: scheme.error,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      );
    }

    final Widget content;
    switch (layout) {
      case _TableLayout.compact:
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(child: VehicleNumberBadge(number: v.vehicleNumber)),
                const Spacer(),
                VehicleStatusChip(status: v.status),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            Text(v.displayName, style: theme.textTheme.titleSmall),
            Text('${v.company} · ${v.type}', style: muted),
            const SizedBox(height: AppSpacing.xs),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        );
      case _TableLayout.medium:
        content = Row(
          children: [
            Expanded(
              flex: _numberFlex,
              child: Align(
                alignment: Alignment.centerLeft,
                child: VehicleNumberBadge(number: v.vehicleNumber),
              ),
            ),
            Expanded(
              flex: _brandFlex + _modelFlex + _companyFlex,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.displayName, style: theme.textTheme.titleSmall),
                  Text('${v.company} · ${v.type}', style: muted),
                ],
              ),
            ),
            Expanded(
              flex: _statusFlex,
              child: Align(
                alignment: Alignment.centerLeft,
                child: VehicleStatusChip(status: v.status),
              ),
            ),
            SizedBox(
              width: _actionsWidth(layout),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: actions,
              ),
            ),
          ],
        );
      case _TableLayout.full:
        content = Row(
          children: [
            Expanded(
              flex: _numberFlex,
              child: Align(
                alignment: Alignment.centerLeft,
                child: VehicleNumberBadge(number: v.vehicleNumber),
              ),
            ),
            Expanded(flex: _companyFlex, child: Text(v.company)),
            Expanded(flex: _typeFlex, child: typeLabel),
            Expanded(
              flex: _brandFlex,
              child: Text(v.brand, style: theme.textTheme.titleSmall),
            ),
            Expanded(flex: _modelFlex, child: Text(v.model)),
            Expanded(
              flex: _statusFlex,
              child: Align(
                alignment: Alignment.centerLeft,
                child: VehicleStatusChip(status: v.status),
              ),
            ),
            SizedBox(
              width: _actionsWidth(layout),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: actions,
              ),
            ),
          ],
        );
    }

    return Semantics(
      container: true,
      label:
          '${v.vehicleNumber}, ${v.displayName}, ${v.type}, '
          '${v.company}, status ${v.status.label}',
      child: InkWell(
        onTap: widget.busy ? null : widget.onOpen,
        onHover: (value) => setState(() => _hovered = value),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: vehicleStatusColor(v.status), width: 4),
            ),
          ),
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.fromLTRB(
              _hovered ? AppSpacing.xl : AppSpacing.lg,
              AppSpacing.sm + 2,
              AppSpacing.lg,
              AppSpacing.sm + 2,
            ),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: widget.busy ? 0.55 : 1,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
