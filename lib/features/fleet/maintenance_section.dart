import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_pill.dart';
import '../../models/fleet/maintenance_record.dart';
import '../vehicles/vehicle_scope.dart';
import 'fleet_services.dart';
import 'maintenance_dialog.dart';
import 'paged_controller.dart';
import 'sort_options.dart';
import 'status_style.dart';
import 'widgets/dialog_support.dart';
import 'widgets/fleet_widgets.dart';
import 'widgets/toolbar_and_pickers.dart';

/// Searchable, filterable list of maintenance records with add, edit and
/// delete. Shows every vehicle's records, or one vehicle's when [vehicleId] is set.
class MaintenanceSection extends StatefulWidget {
  const MaintenanceSection({
    super.key,
    this.vehicleId,
    this.vehicleNumber,
    this.initialStatus,
    this.initialOverdue,
  });

  final int? vehicleId;
  final String? vehicleNumber;
  final MaintenanceStatus? initialStatus;
  final bool? initialOverdue;

  @override
  State<MaintenanceSection> createState() => _MaintenanceSectionState();
}

class _MaintenanceSectionState extends State<MaintenanceSection> {
  late final PagedController<MaintenanceRecord> _controller;
  late final FleetServices _fleet;
  String _query = '';
  MaintenanceStatus? _status;
  MaintenanceType? _type;
  bool? _overdue;
  String _sort = maintenanceSorts.first.value;
  final _deleting = <int>{};

  bool get _hasFilters =>
      _query.trim().isNotEmpty ||
      _status != null ||
      _type != null ||
      _overdue != null;

  @override
  void initState() {
    super.initState();
    _fleet = FleetScope.of(context);
    _status = widget.initialStatus;
    _overdue = widget.initialOverdue;
    _controller = PagedController<MaintenanceRecord>(
      (page, size) => _fleet.maintenance.list(
        vehicleId: widget.vehicleId,
        status: _status,
        type: _type,
        overdue: _overdue,
        query: _query,
        sort: _sort,
        page: page,
        size: size,
      ),
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _filtersChanged(VoidCallback change) {
    setState(change);
    _controller.reload();
  }

  /// Starting or finishing work changes the vehicle's status on the server, so
  /// the vehicle list the rest of the app holds must be re-read too.
  void _refreshAll() {
    _controller.load();
    VehicleScope.of(context).load();
  }

  Future<void> _add() async {
    final saved = await showMaintenanceDialog(
      context,
      vehicleId: widget.vehicleId,
      vehicleNumber: widget.vehicleNumber,
    );
    if (saved == null || !mounted) return;
    showSuccess(context, 'Maintenance for ${saved.vehicleNumber} added');
    _refreshAll();
  }

  Future<void> _edit(MaintenanceRecord record) async {
    final saved = await showMaintenanceDialog(context, record: record);
    if (saved == null || !mounted) return;
    showSuccess(context, 'Maintenance for ${saved.vehicleNumber} updated');
    _refreshAll();
  }

  Future<void> _delete(MaintenanceRecord record) async {
    if (_deleting.contains(record.id)) return;
    final confirmed = await confirmDialog(
      context,
      title: 'Delete this maintenance record?',
      message:
          '"${record.description}" for ${record.vehicleNumber} will be removed.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting.add(record.id));
    try {
      await _fleet.maintenance.delete(record.id);
      if (!mounted) return;
      showSuccess(context, 'Maintenance record deleted');
      _refreshAll();
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(context, 'Could not delete the record. ${e.message}');
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(record.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListToolbar(
          filters: FilterBar(
            children: [
              SearchBox(
                label: 'Search maintenance',
                hint: widget.vehicleId == null
                    ? 'Description, provider or vehicle'
                    : 'Description or provider',
                onChanged: (v) => _filtersChanged(() => _query = v),
              ),
              FilterDropdown<MaintenanceStatus>(
                label: 'Status',
                allLabel: 'All statuses',
                value: _status,
                options: {for (final s in MaintenanceStatus.values) s: s.label},
                onChanged: (v) => _filtersChanged(() => _status = v),
              ),
              FilterDropdown<MaintenanceType>(
                label: 'Type',
                allLabel: 'All types',
                value: _type,
                options: {for (final t in MaintenanceType.values) t: t.label},
                onChanged: (v) => _filtersChanged(() => _type = v),
              ),
              FilterDropdown<bool>(
                label: 'Timing',
                allLabel: 'On time or overdue',
                value: _overdue,
                options: const {true: 'Overdue only', false: 'Not overdue'},
                onChanged: (v) => _filtersChanged(() => _overdue = v),
              ),
              SortDropdown(
                options: maintenanceSorts,
                value: _sort,
                onChanged: (v) => _filtersChanged(() => _sort = v),
              ),
            ],
          ),
          action: AppButton(
            label: 'Add maintenance',
            icon: Icons.add_task,
            onPressed: _add,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ListenableBuilder(listenable: _controller, builder: _content),
      ],
    );
  }

  Widget _content(BuildContext context, Widget? _) {
    switch (_controller.phase) {
      case LoadPhase.loading:
        return const LoadingView(label: 'Loading maintenance…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load maintenance',
          message: _controller.error ?? 'Something went wrong.',
          onRetry: _controller.load,
        );
      case LoadPhase.ready:
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.error != null)
          RefreshErrorBanner(
            message: _controller.error!,
            onRetry: _controller.load,
          ),
        if (_controller.items.isEmpty)
          EmptyView(
            icon: _hasFilters ? Icons.search_off : Icons.build_outlined,
            title: _hasFilters
                ? 'No maintenance records match your filters'
                : 'No maintenance records yet',
            message: _hasFilters
                ? 'Try a different search or clear the filters.'
                : 'Schedule services and repairs to keep the fleet roadworthy.',
            actionLabel: _hasFilters ? 'Clear filters' : 'Add maintenance',
            actionIcon: _hasFilters
                ? Icons.filter_alt_off_outlined
                : Icons.add_task,
            onAction: _hasFilters
                ? () => _filtersChanged(() {
                    _query = '';
                    _status = null;
                    _type = null;
                    _overdue = null;
                  })
                : _add,
          )
        else
          RecordList(rows: [for (final r in _controller.items) _row(r)]),
        PagerBar(
          page: _controller.page,
          pageSize: _controller.pageSize,
          shown: _controller.items.length,
          total: _controller.totalElements,
          hasPrevious: _controller.hasPrevious,
          hasNext: _controller.hasNext,
          onPrevious: _controller.previous,
          onNext: _controller.next,
          noun: 'records',
        ),
      ],
    );
  }

  String _money(double value) => value.toStringAsFixed(2);

  Widget _row(MaintenanceRecord r) {
    final busy = _deleting.contains(r.id);
    final accent = r.overdue
        ? AppColors.danger
        : maintenanceStatusColor(r.status);
    return Opacity(
      opacity: busy ? 0.55 : 1,
      child: RecordRow(
        accent: accent,
        title: r.description,
        details: [
          [
            if (widget.vehicleId == null) r.vehicleNumber,
            r.type.label,
            if (r.serviceProvider != null) r.serviceProvider!,
          ].join(' · '),
          [
            'Scheduled ${displayDate(r.scheduledDate)}',
            if (r.completedDate != null)
              'Completed ${displayDate(r.completedDate!)}',
          ].join(' · '),
          [
            if (r.cost != null) 'Cost ${_money(r.cost!)}',
            if (r.odometerKm != null) '${r.odometerKm} km',
          ].join(' · '),
          if (r.notes != null) r.notes!,
        ],
        badges: [
          StatusPill(
            label: r.status.label,
            color: maintenanceStatusColor(r.status),
          ),
          if (r.overdue)
            const StatusPill(label: 'Overdue', color: AppColors.danger),
        ],
        actions: busy
            ? const [
                Padding(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Edit ${r.description}',
                  onPressed: () => _edit(r),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete ${r.description}',
                  onPressed: () => _delete(r),
                  color: Theme.of(context).colorScheme.error,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
      ),
    );
  }
}
