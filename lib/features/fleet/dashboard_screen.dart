import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_pill.dart';
import '../../models/fleet/dashboard.dart';
import '../../models/fleet/expiry_item.dart';
import '../../models/fleet/expiry_status.dart';
import '../../models/fleet/maintenance_record.dart';
import 'async_controller.dart';
import 'expiries_screen.dart';
import 'fleet_services.dart';
import 'paged_controller.dart';
import 'route_args.dart';
import 'status_style.dart';
import 'widgets/fleet_widgets.dart';

/// Key fleet statistics: the size of the fleet, what needs attention, recent
/// maintenance, and the most urgent expiries and jobs.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final AsyncController<Dashboard> _controller;

  @override
  void initState() {
    super.initState();
    final fleet = FleetScope.of(context);
    _controller = AsyncController<Dashboard>(fleet.dashboard.dashboard)..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(String route, [Object? args]) =>
      Navigator.of(context).pushNamed(route, arguments: args);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListView(
      padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
      children: [
        FadeSlideIn(
          child: PageHeader(
            title: 'Dashboard',
            subtitle: 'Fleet overview and what needs your attention',
            action: IconButton(
              tooltip: 'Refresh dashboard',
              onPressed: _controller.load,
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ListenableBuilder(listenable: _controller, builder: _content),
      ],
    );
  }

  Widget _content(BuildContext context, Widget? _) {
    switch (_controller.phase) {
      case LoadPhase.loading:
        return const LoadingView(label: 'Loading dashboard…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load the dashboard',
          message: _controller.error ?? 'Something went wrong.',
          onRetry: _controller.load,
        );
      case LoadPhase.ready:
        break;
    }
    final d = _controller.data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.error != null)
          RefreshErrorBanner(
            message: _controller.error!,
            onRetry: _controller.load,
          ),
        _Section(title: 'Fleet overview', cards: _overview(d)),
        const SizedBox(height: AppSpacing.lg),
        _Section(title: 'Needs attention', cards: _attention(d)),
        const SizedBox(height: AppSpacing.lg),
        _Section(title: 'Maintenance, last 30 days', cards: _recentWork(d)),
        const SizedBox(height: AppSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final expiries = _UpcomingExpiries(
              items: d.upcomingExpiries,
              onViewAll: () => _go(AppRoutes.expiries),
            );
            final work = _UpcomingMaintenance(
              items: d.upcomingMaintenance,
              onViewAll: () => _go(AppRoutes.maintenance),
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  expiries,
                  const SizedBox(height: AppSpacing.md),
                  work,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: expiries),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: work),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _VehiclesByType(counts: d.vehiclesByType),
      ],
    );
  }

  List<StatCard> _overview(Dashboard d) => [
    StatCard(
      label: 'Total vehicles',
      value: '${d.vehicles.total}',
      icon: Icons.directions_car_outlined,
      color: AppColors.navy,
      caption:
          '${d.vehicles.active} active · ${d.vehicles.underMaintenance} in maintenance · ${d.vehicles.inactive} inactive',
      onTap: () => _go(AppRoutes.vehicles),
    ),
    StatCard(
      label: 'Vehicles available',
      value: '${d.vehicles.available}',
      icon: Icons.check_circle_outline,
      color: AppColors.success,
      caption: 'Active, no driver',
      onTap: () => _go(AppRoutes.vehicles),
    ),
    StatCard(
      label: 'Vehicles in use',
      value: '${d.vehicles.assigned}',
      icon: Icons.route_outlined,
      color: AppColors.info,
      caption: 'With a driver',
      onTap: () => _go(AppRoutes.assignments),
    ),
    StatCard(
      label: 'Active drivers',
      value: '${d.drivers.active}',
      icon: Icons.badge_outlined,
      color: AppColors.navyLight,
      caption:
          '${d.drivers.available} available · ${d.drivers.onLeave} on leave · ${d.drivers.inactive} inactive',
      onTap: () => _go(AppRoutes.drivers),
    ),
  ];

  /// Red or amber when there is something to do, calm green when there is not.
  Color _tone(int count, Color alert) => count > 0 ? alert : AppColors.success;

  List<StatCard> _attention(Dashboard d) => [
    StatCard(
      label: 'Expired documents',
      value: '${d.documents.expired}',
      icon: Icons.description_outlined,
      color: _tone(d.documents.expired, AppColors.danger),
      onTap: () => _go(
        AppRoutes.documents,
        const DocumentsArgs(expiryStatus: ExpiryStatus.expired),
      ),
    ),
    StatCard(
      label: 'Documents expiring soon',
      value: '${d.documents.expiringSoon}',
      icon: Icons.event_busy_outlined,
      color: _tone(d.documents.expiringSoon, AppColors.warning),
      caption: 'Within ${d.expiryWarningDays} days',
      onTap: () => _go(
        AppRoutes.documents,
        const DocumentsArgs(expiryStatus: ExpiryStatus.expiringSoon),
      ),
    ),
    StatCard(
      label: 'Expired licences',
      value: '${d.licenses.expired}',
      icon: Icons.credit_card_off_outlined,
      color: _tone(d.licenses.expired, AppColors.danger),
      onTap: () => _go(
        AppRoutes.drivers,
        const DriversArgs(licenseStatus: ExpiryStatus.expired),
      ),
    ),
    StatCard(
      label: 'Licences expiring soon',
      value: '${d.licenses.expiringSoon}',
      icon: Icons.credit_card_outlined,
      color: _tone(d.licenses.expiringSoon, AppColors.warning),
      caption: 'Within ${d.expiryWarningDays} days',
      onTap: () => _go(
        AppRoutes.drivers,
        const DriversArgs(licenseStatus: ExpiryStatus.expiringSoon),
      ),
    ),
    StatCard(
      label: 'Overdue maintenance',
      value: '${d.maintenance.overdue}',
      icon: Icons.warning_amber_rounded,
      color: _tone(d.maintenance.overdue, AppColors.danger),
      onTap: () =>
          _go(AppRoutes.maintenance, const MaintenanceArgs(overdue: true)),
    ),
    StatCard(
      label: 'Maintenance in progress',
      value: '${d.maintenance.inProgress}',
      icon: Icons.build_outlined,
      color: d.maintenance.inProgress > 0
          ? AppColors.warning
          : AppColors.neutral,
      caption: '${d.maintenance.scheduled} scheduled',
      onTap: () => _go(
        AppRoutes.maintenance,
        const MaintenanceArgs(status: MaintenanceStatus.inProgress),
      ),
    ),
  ];

  List<StatCard> _recentWork(Dashboard d) => [
    StatCard(
      label: 'Jobs completed',
      value: '${d.maintenance.completedLast30Days}',
      icon: Icons.task_alt,
      color: AppColors.success,
      onTap: () => _go(
        AppRoutes.maintenance,
        const MaintenanceArgs(status: MaintenanceStatus.completed),
      ),
    ),
    StatCard(
      label: 'Maintenance cost',
      value: d.maintenance.costLast30Days.toStringAsFixed(2),
      icon: Icons.payments_outlined,
      color: AppColors.navy,
      caption: 'Completed jobs',
    ),
  ];
}

/// A titled grid of stat cards that is 4, 2 or 1 column wide.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.cards});

  final String title;
  final List<StatCard> cards;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: AppSpacing.sm + 4),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = AppSpacing.md;
            final columns = constraints.maxWidth >= 1000
                ? 4
                : constraints.maxWidth >= 560
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final c in cards) SizedBox(width: width, child: c),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.onViewAll,
    required this.empty,
    required this.rows,
  });

  final String title;
  final VoidCallback onViewAll;
  final String empty;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                ),
                TextButton(onPressed: onViewAll, child: const Text('View all')),
              ],
            ),
          ),
          const Divider(height: 1),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                empty,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              rows[i],
            ],
        ],
      ),
    );
  }
}

class _UpcomingExpiries extends StatelessWidget {
  const _UpcomingExpiries({required this.items, required this.onViewAll});

  final List<ExpiryItem> items;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Most urgent expiries',
    onViewAll: onViewAll,
    empty: 'No documents or licences are expired or expiring soon.',
    rows: [for (final i in items) expiryRow(context, i)],
  );
}

class _UpcomingMaintenance extends StatelessWidget {
  const _UpcomingMaintenance({required this.items, required this.onViewAll});

  final List<MaintenanceRecord> items;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Next scheduled maintenance',
    onViewAll: onViewAll,
    empty: 'No maintenance is scheduled.',
    rows: [
      for (final r in items)
        RecordRow(
          accent: r.overdue ? AppColors.danger : AppColors.info,
          title: r.description,
          details: [
            '${r.vehicleNumber} · ${r.type.label} · ${displayDate(r.scheduledDate)}',
          ],
          badges: [
            if (r.overdue)
              const StatusPill(label: 'Overdue', color: AppColors.danger)
            else
              StatusPill(
                label: r.status.label,
                color: maintenanceStatusColor(r.status),
              ),
          ],
        ),
    ],
  );
}

class _VehiclesByType extends StatelessWidget {
  const _VehiclesByType({required this.counts});

  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final max = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Vehicles by type',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.sm + 4),
            if (counts.isEmpty)
              Text(
                'No vehicles registered yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final e in counts.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Semantics(
                    label: '${e.key}: ${e.value}',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            e.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: max == 0 ? 0 : e.value / max,
                              minHeight: 10,
                              backgroundColor: AppColors.tableHeader,
                              color: AppColors.navyLight,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm + 4),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '${e.value}',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
