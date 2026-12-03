import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/state_views.dart';
import '../../models/fleet/assignment.dart';
import '../../models/vehicle.dart';
import '../vehicles/vehicle_controller.dart';
import '../vehicles/vehicle_scope.dart';
import '../vehicles/widgets/vehicle_visuals.dart';
import 'assign_dialog.dart';
import 'assignments_section.dart';
import 'async_controller.dart';
import 'documents_section.dart';
import 'fleet_services.dart';
import 'maintenance_section.dart';
import 'paged_controller.dart';
import 'widgets/dialog_support.dart';

enum _Tab { documents, maintenance, history }

/// Everything about one vehicle: its details, current driver, documents,
/// maintenance and assignment history. The vehicle itself comes from the
/// shared vehicle list, so edits and status changes show up here at once.
class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({super.key, required this.vehicleId});

  final int vehicleId;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  late final VehicleController _vehicles;
  late final FleetServices _fleet;
  late final AsyncController<Assignment?> _driver;
  _Tab _tab = _Tab.documents;
  int _historyVersion = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _vehicles = VehicleScope.of(context)..ensureLoaded();
    _fleet = FleetScope.of(context);
    _driver = AsyncController<Assignment?>(() async {
      final page = await _fleet.assignments.list(
        active: true,
        vehicleId: widget.vehicleId,
        size: 1,
      );
      return page.items.isEmpty ? null : page.items.first;
    })..load();
  }

  @override
  void dispose() {
    _driver.dispose();
    super.dispose();
  }

  Vehicle? get _vehicle {
    for (final v in _vehicles.vehicles) {
      if (v.id == widget.vehicleId) return v;
    }
    return null;
  }

  void _assignmentChanged() {
    _driver.load();
    setState(() => _historyVersion++);
  }

  Future<void> _assign(Vehicle vehicle) async {
    final saved = await showAssignDialog(context, vehicle: vehicle);
    if (saved == null || !mounted) return;
    showSuccess(
      context,
      '${saved.driverName} assigned to ${saved.vehicleNumber}',
    );
    _assignmentChanged();
  }

  Future<void> _change(Assignment a) async {
    final saved = await showChangeDriverDialog(context, current: a);
    if (saved == null || !mounted) return;
    showSuccess(
      context,
      '${saved.driverName} now drives ${saved.vehicleNumber}',
    );
    _assignmentChanged();
  }

  Future<void> _unassign(Assignment a) async {
    if (_busy) return;
    final confirmed = await confirmDialog(
      context,
      title: 'End this assignment?',
      message:
          '${a.driverName} will no longer be driving ${a.vehicleNumber}. '
          'The assignment stays in the history.',
      confirmLabel: 'End assignment',
      icon: Icons.link_off,
      danger: false,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await _fleet.assignments.end(a.id);
      if (!mounted) return;
      showSuccess(
        context,
        '${a.driverName} is no longer driving ${a.vehicleNumber}',
      );
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(context, 'Could not end the assignment. ${e.message}');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _assignmentChanged();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListenableBuilder(
      listenable: _vehicles,
      builder: (context, _) {
        final vehicle = _vehicle;
        return ListView(
          padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
          children: [
            FadeSlideIn(
              child: PageHeader(
                title: vehicle?.vehicleNumber ?? 'Vehicle',
                subtitle: vehicle == null
                    ? null
                    : '${vehicle.displayName} · ${vehicle.type}',
                leading: IconButton.filledTonal(
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                action: vehicle == null
                    ? null
                    : AppButton(
                        label: 'Edit',
                        icon: Icons.edit_outlined,
                        variant: AppButtonVariant.outlined,
                        onPressed: () => Navigator.of(
                          context,
                        ).pushNamed(AppRoutes.vehicleEdit, arguments: vehicle),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (vehicle == null)
              _missing()
            else ...[
              _summary(vehicle),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final t in _Tab.values)
                    ChoiceChip(
                      label: Text(switch (t) {
                        _Tab.documents => 'Documents',
                        _Tab.maintenance => 'Maintenance',
                        _Tab.history => 'Assignment history',
                      }),
                      selected: _tab == t,
                      onSelected: (_) => setState(() => _tab = t),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _section(vehicle),
            ],
          ],
        );
      },
    );
  }

  Widget _missing() {
    if (_vehicles.phase == VehicleListPhase.loading) {
      return const LoadingView(label: 'Loading vehicle…');
    }
    if (_vehicles.phase == VehicleListPhase.failed) {
      return ErrorView(
        title: 'Could not load the vehicle',
        message: _vehicles.error ?? 'Something went wrong.',
        onRetry: _vehicles.load,
      );
    }
    return EmptyView(
      icon: Icons.search_off,
      title: 'Vehicle not found',
      message: 'It may have been deleted. Go back to the vehicle list.',
      actionLabel: 'Back to vehicles',
      onAction: () => Navigator.of(context).pop(),
    );
  }

  Widget _section(Vehicle vehicle) => switch (_tab) {
    _Tab.documents => DocumentsSection(
      key: ValueKey('docs-${vehicle.id}'),
      vehicleId: vehicle.id,
      vehicleNumber: vehicle.vehicleNumber,
    ),
    _Tab.maintenance => MaintenanceSection(
      key: ValueKey('maintenance-${vehicle.id}'),
      vehicleId: vehicle.id,
      vehicleNumber: vehicle.vehicleNumber,
    ),
    _Tab.history => AssignmentsSection(
      key: ValueKey('history-${vehicle.id}-$_historyVersion'),
      vehicleId: vehicle.id,
    ),
  };

  Widget _summary(Vehicle v) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    Widget fact(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: muted),
        const SizedBox(height: 4),
        value,
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.xl,
              runSpacing: AppSpacing.md,
              children: [
                fact(
                  'Vehicle number',
                  VehicleNumberBadge(number: v.vehicleNumber),
                ),
                fact(
                  'Company',
                  Text(v.company, style: theme.textTheme.titleSmall),
                ),
                fact(
                  'Type',
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(vehicleTypeIcon(v.type), size: 18),
                      const SizedBox(width: AppSpacing.sm),
                      Text(v.type, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
                fact('Status', VehicleStatusChip(status: v.status)),
              ],
            ),
            const Divider(height: AppSpacing.lg + 8),
            ListenableBuilder(
              listenable: _driver,
              builder: (context, _) => _driverRow(v),
            ),
          ],
        ),
      ),
    );
  }

  Widget _driverRow(Vehicle v) {
    final theme = Theme.of(context);
    switch (_driver.phase) {
      case LoadPhase.loading:
        return const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: AppSpacing.sm + 4),
            Text('Loading driver…'),
          ],
        );
      case LoadPhase.failed:
        return Row(
          children: [
            Expanded(
              child: Text(
                'Could not load the current driver. ${_driver.error ?? ''}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            TextButton(onPressed: _driver.load, child: const Text('Retry')),
          ],
        );
      case LoadPhase.ready:
        final current = _driver.data;
        final canAssign = v.status == VehicleStatus.active;
        final info = Row(
          children: [
            Icon(
              current == null
                  ? Icons.person_off_outlined
                  : Icons.person_outline,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    current == null
                        ? 'No driver assigned'
                        : 'Driven by ${current.driverName}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    current == null
                        ? (canAssign
                              ? 'This vehicle is available.'
                              : 'Only active vehicles can be assigned a driver.')
                        : 'Since ${displayDateTime(current.assignedAt)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
        // A Wrap so the buttons drop under the text on a phone.
        final buttons = Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (current == null)
              AppButton(
                label: 'Assign driver',
                icon: Icons.link,
                onPressed: canAssign ? () => _assign(v) : null,
              )
            else ...[
              AppButton(
                label: 'Change driver',
                icon: Icons.swap_horiz,
                variant: AppButtonVariant.outlined,
                onPressed: _busy ? null : () => _change(current),
              ),
              AppButton(
                label: 'End assignment',
                icon: Icons.link_off,
                variant: AppButtonVariant.outlined,
                isLoading: _busy,
                onPressed: () => _unassign(current),
              ),
            ],
          ],
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  info,
                  const SizedBox(height: AppSpacing.sm + 4),
                  buttons,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: AppSpacing.md),
                buttons,
              ],
            );
          },
        );
    }
  }
}
