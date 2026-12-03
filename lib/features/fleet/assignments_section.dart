import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_pill.dart';
import '../../models/fleet/assignment.dart';
import 'assign_dialog.dart';
import 'fleet_services.dart';
import 'paged_controller.dart';
import 'sort_options.dart';
import 'widgets/dialog_support.dart';
import 'widgets/fleet_widgets.dart';
import 'widgets/toolbar_and_pickers.dart';

/// Assignment list with search and an active/ended filter, plus "Assign driver"
/// and "End assignment". On a vehicle's page ([vehicleId] set) it is that
/// vehicle's history and has no assign button (the page has its own).
class AssignmentsSection extends StatefulWidget {
  const AssignmentsSection({super.key, this.vehicleId, this.onChanged});

  final int? vehicleId;

  /// Called after an assignment was created or ended.
  final VoidCallback? onChanged;

  @override
  State<AssignmentsSection> createState() => _AssignmentsSectionState();
}

class _AssignmentsSectionState extends State<AssignmentsSection> {
  late final PagedController<Assignment> _controller;
  late final FleetServices _fleet;
  String _query = '';
  bool? _active;
  String _sort = assignmentSorts.first.value;
  final _ending = <int>{};

  bool get _hasFilters => _query.trim().isNotEmpty || _active != null;

  @override
  void initState() {
    super.initState();
    _fleet = FleetScope.of(context);
    _controller = PagedController<Assignment>(
      (page, size) => _fleet.assignments.list(
        active: _active,
        vehicleId: widget.vehicleId,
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

  Future<void> _assign() async {
    final saved = await showAssignDialog(context);
    if (saved == null || !mounted) return;
    showSuccess(
      context,
      '${saved.driverName} assigned to ${saved.vehicleNumber}',
    );
    _controller.load();
    widget.onChanged?.call();
  }

  Future<void> _change(Assignment a) async {
    final saved = await showChangeDriverDialog(context, current: a);
    if (saved == null || !mounted) return;
    showSuccess(
      context,
      '${saved.driverName} now drives ${saved.vehicleNumber}',
    );
    _controller.load();
    widget.onChanged?.call();
  }

  Future<void> _end(Assignment a) async {
    if (_ending.contains(a.id)) return;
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
    setState(() => _ending.add(a.id));
    try {
      await _fleet.assignments.end(a.id);
      if (!mounted) return;
      showSuccess(
        context,
        '${a.driverName} is no longer driving ${a.vehicleNumber}',
      );
      await _controller.load();
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(context, 'Could not end the assignment. ${e.message}');
        // It may already have been ended elsewhere; show what the server holds.
        _controller.load();
      }
    } finally {
      if (mounted) setState(() => _ending.remove(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = FilterBar(
      children: [
        SearchBox(
          label: 'Search assignments',
          hint: widget.vehicleId == null ? 'Vehicle or driver' : 'Driver',
          onChanged: (v) => _filtersChanged(() => _query = v),
        ),
        FilterDropdown<bool>(
          label: 'State',
          allLabel: 'Active and ended',
          value: _active,
          options: const {true: 'Active', false: 'Ended'},
          onChanged: (v) => _filtersChanged(() => _active = v),
        ),
        SortDropdown(
          options: assignmentSorts,
          value: _sort,
          onChanged: (v) => _filtersChanged(() => _sort = v),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.vehicleId == null)
          ListToolbar(
            filters: filters,
            action: AppButton(
              label: 'Assign driver',
              icon: Icons.link,
              onPressed: _assign,
            ),
          )
        else
          filters,
        const SizedBox(height: AppSpacing.md),
        ListenableBuilder(listenable: _controller, builder: _content),
      ],
    );
  }

  Widget _content(BuildContext context, Widget? _) {
    switch (_controller.phase) {
      case LoadPhase.loading:
        return const LoadingView(label: 'Loading assignments…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load assignments',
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
            icon: _hasFilters ? Icons.search_off : Icons.link_off,
            title: _hasFilters
                ? 'No assignments match your filters'
                : 'No assignments yet',
            message: _hasFilters
                ? 'Try a different search or clear the filters.'
                : widget.vehicleId == null
                ? 'Assign a driver to a vehicle to start tracking who drives what.'
                : 'No driver has been assigned to this vehicle yet.',
            actionLabel: _hasFilters
                ? 'Clear filters'
                : widget.vehicleId == null
                ? 'Assign driver'
                : null,
            actionIcon: _hasFilters
                ? Icons.filter_alt_off_outlined
                : Icons.link,
            onAction: _hasFilters
                ? () => _filtersChanged(() {
                    _query = '';
                    _active = null;
                  })
                : widget.vehicleId == null
                ? _assign
                : null,
          )
        else
          RecordList(rows: [for (final a in _controller.items) _row(a)]),
        PagerBar(
          page: _controller.page,
          pageSize: _controller.pageSize,
          shown: _controller.items.length,
          total: _controller.totalElements,
          hasPrevious: _controller.hasPrevious,
          hasNext: _controller.hasNext,
          onPrevious: _controller.previous,
          onNext: _controller.next,
          noun: 'assignments',
        ),
      ],
    );
  }

  Widget _row(Assignment a) {
    final busy = _ending.contains(a.id);
    return Opacity(
      opacity: busy ? 0.55 : 1,
      child: RecordRow(
        accent: a.active ? AppColors.success : AppColors.neutral,
        title: widget.vehicleId == null
            ? '${a.vehicleNumber} · ${a.driverName}'
            : a.driverName,
        details: [
          a.active
              ? 'Since ${displayDateTime(a.assignedAt)}'
              : '${displayDateTime(a.assignedAt)} – ${displayDateTime(a.unassignedAt!)}',
          if (a.notes != null) a.notes!,
        ],
        badges: [
          StatusPill(
            label: a.active ? 'Active' : 'Ended',
            color: a.active ? AppColors.success : AppColors.neutral,
          ),
        ],
        actions: [
          if (busy)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.sm),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (a.active) ...[
            TextButton.icon(
              onPressed: () => _change(a),
              icon: const Icon(Icons.swap_horiz, size: 18),
              label: const Text('Change driver'),
            ),
            TextButton.icon(
              onPressed: () => _end(a),
              icon: const Icon(Icons.link_off, size: 18),
              label: const Text('End assignment'),
            ),
          ],
        ],
      ),
    );
  }
}
