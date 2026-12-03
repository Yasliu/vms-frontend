import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_pill.dart';
import '../../core/format/dates.dart';
import '../../models/fleet/driver.dart';
import '../../models/fleet/expiry_status.dart';
import 'driver_dialog.dart';
import 'fleet_services.dart';
import 'paged_controller.dart';
import 'route_args.dart';
import 'sort_options.dart';
import 'status_style.dart';
import 'widgets/dialog_support.dart';
import 'widgets/fleet_widgets.dart';
import 'widgets/toolbar_and_pickers.dart';

class DriversScreen extends StatefulWidget {
  const DriversScreen({super.key, this.args});

  final DriversArgs? args;

  @override
  State<DriversScreen> createState() => _DriversScreenState();
}

class _DriversScreenState extends State<DriversScreen> {
  late final PagedController<Driver> _controller;
  late final FleetServices _fleet;
  late String _query;
  DriverStatus? _status;
  ExpiryStatus? _license;
  bool? _assigned;
  String _sort = driverSorts.first.value;
  final _deleting = <int>{};

  bool get _hasFilters =>
      _query.trim().isNotEmpty ||
      _status != null ||
      _license != null ||
      _assigned != null;

  @override
  void initState() {
    super.initState();
    _fleet = FleetScope.of(context);
    _query = widget.args?.query ?? '';
    _license = widget.args?.licenseStatus;
    _controller = PagedController<Driver>(
      (page, size) => _fleet.drivers.list(
        query: _query,
        status: _status,
        licenseStatus: _license,
        assigned: _assigned,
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

  Future<void> _add() async {
    final saved = await showDriverDialog(context);
    if (saved == null || !mounted) return;
    showSuccess(context, '${saved.fullName} added');
    _controller.load();
  }

  Future<void> _edit(Driver driver) async {
    final saved = await showDriverDialog(context, driver: driver);
    if (saved == null || !mounted) return;
    showSuccess(context, '${saved.fullName} updated');
    _controller.load();
  }

  Future<void> _delete(Driver driver) async {
    if (_deleting.contains(driver.id)) return;
    final confirmed = await confirmDialog(
      context,
      title: 'Delete this driver?',
      message:
          '${driver.fullName} (${driver.licenseNumber}) will be removed, '
          'along with their past assignment history.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting.add(driver.id));
    try {
      await _fleet.drivers.delete(driver.id);
      if (!mounted) return;
      showSuccess(context, '${driver.fullName} deleted');
      await _controller.load();
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(
          context,
          'Could not delete ${driver.fullName}. ${e.message}',
        );
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(driver.id));
    }
  }

  void _clearFilters() => _filtersChanged(() {
    _query = '';
    _status = null;
    _license = null;
    _assigned = null;
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListView(
      padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
      children: [
        const FadeSlideIn(
          child: PageHeader(
            title: 'Drivers',
            subtitle: 'Manage drivers and their licences',
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ListToolbar(
          filters: FilterBar(
            children: [
              SearchBox(
                key: ValueKey('driver-search-$_query'),
                label: 'Search drivers',
                hint: 'Name, licence, phone or email',
                initialText: _query,
                onChanged: (v) => _filtersChanged(() => _query = v),
              ),
              FilterDropdown<DriverStatus>(
                label: 'Status',
                allLabel: 'All statuses',
                value: _status,
                options: {for (final s in DriverStatus.values) s: s.label},
                onChanged: (v) => _filtersChanged(() => _status = v),
              ),
              FilterDropdown<ExpiryStatus>(
                label: 'Licence',
                allLabel: 'Any licence state',
                value: _license,
                options: const {
                  ExpiryStatus.expired: 'Expired',
                  ExpiryStatus.expiringSoon: 'Expiring soon',
                  ExpiryStatus.valid: 'Valid',
                },
                onChanged: (v) => _filtersChanged(() => _license = v),
              ),
              FilterDropdown<bool>(
                label: 'Vehicle',
                allLabel: 'Assigned or not',
                value: _assigned,
                options: const {true: 'Has a vehicle', false: 'No vehicle'},
                onChanged: (v) => _filtersChanged(() => _assigned = v),
              ),
              SortDropdown(
                options: driverSorts,
                value: _sort,
                onChanged: (v) => _filtersChanged(() => _sort = v),
              ),
            ],
          ),
          action: AppButton(
            label: 'Add driver',
            icon: Icons.person_add_alt_1_outlined,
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
        return const LoadingView(label: 'Loading drivers…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load drivers',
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
            icon: _hasFilters ? Icons.search_off : Icons.badge_outlined,
            title: _hasFilters
                ? 'No drivers match your filters'
                : 'No drivers yet',
            message: _hasFilters
                ? 'Try a different search or clear the filters.'
                : 'Add your first driver to start assigning vehicles.',
            actionLabel: _hasFilters ? 'Clear filters' : 'Add driver',
            actionIcon: _hasFilters
                ? Icons.filter_alt_off_outlined
                : Icons.person_add_alt_1_outlined,
            onAction: _hasFilters ? _clearFilters : _add,
          )
        else
          RecordList(rows: [for (final d in _controller.items) _row(d)]),
        PagerBar(
          page: _controller.page,
          pageSize: _controller.pageSize,
          shown: _controller.items.length,
          total: _controller.totalElements,
          hasPrevious: _controller.hasPrevious,
          hasNext: _controller.hasNext,
          onPrevious: _controller.previous,
          onNext: _controller.next,
          noun: 'drivers',
        ),
      ],
    );
  }

  Widget _row(Driver d) {
    final busy = _deleting.contains(d.id);
    return Opacity(
      opacity: busy ? 0.55 : 1,
      child: RecordRow(
        accent: driverStatusColor(d.status),
        title: d.fullName,
        details: [
          'Licence ${d.licenseNumber} · ${displayDate(d.licenseExpiryDate)}',
          [
            if (d.phone != null) d.phone!,
            if (d.email != null) d.email!,
          ].join(' · '),
        ],
        badges: [
          StatusPill(label: d.status.label, color: driverStatusColor(d.status)),
          ExpiryBadge(
            status: d.licenseStatus,
            daysRemaining: d.licenseDaysRemaining,
            date: d.licenseExpiryDate,
          ),
          if (d.isAssigned)
            StatusPill(
              label: 'Driving ${d.currentVehicleNumber}',
              color: AppColors.info,
            ),
        ],
        actions: busy
            ? [
                const Padding(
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
                  tooltip: 'Edit ${d.fullName}',
                  onPressed: () => _edit(d),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete ${d.fullName}',
                  onPressed: () => _delete(d),
                  color: Theme.of(context).colorScheme.error,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
      ),
    );
  }
}
