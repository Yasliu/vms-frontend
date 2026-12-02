import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/state_views.dart';
import '../../models/fleet/expiry_item.dart';
import '../../models/fleet/expiry_status.dart';
import 'async_controller.dart';
import 'fleet_services.dart';
import 'paged_controller.dart';
import 'route_args.dart';
import 'status_style.dart';
import 'widgets/fleet_widgets.dart';

/// Opens whatever an expiry item is about: the vehicle for a document, the
/// driver for a licence.
void openExpiryItem(BuildContext context, ExpiryItem item) {
  switch (item.kind) {
    case ExpiryKind.vehicleDocument:
      Navigator.of(context)
          .pushNamed(AppRoutes.vehicleDetail, arguments: item.subjectId);
    case ExpiryKind.driverLicense:
      Navigator.of(context).pushNamed(
        AppRoutes.drivers,
        arguments: DriversArgs(query: item.subject),
      );
  }
}

/// Everything that is expired or about to expire, documents and licences
/// together, most urgent first.
class ExpiriesScreen extends StatefulWidget {
  const ExpiriesScreen({super.key});

  @override
  State<ExpiriesScreen> createState() => _ExpiriesScreenState();
}

class _ExpiriesScreenState extends State<ExpiriesScreen> {
  static const _windows = [30, 60, 90, 180, 365];

  late final AsyncController<List<ExpiryItem>> _controller;
  ExpiryStatus? _status;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    final fleet = FleetScope.of(context);
    _controller = AsyncController<List<ExpiryItem>>(
      () => fleet.dashboard.expiries(days: _days, status: _status),
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(VoidCallback change) {
    setState(change);
    _controller.load();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListView(
      padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
      children: [
        FadeSlideIn(
          child: PageHeader(
            title: 'Expiry tracking',
            subtitle:
                'Documents and driving licences that are expired or '
                'expiring soon',
            action: IconButton(
              tooltip: 'Refresh expiries',
              onPressed: _controller.load,
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: _status == null,
              onSelected: (_) => _changed(() => _status = null),
            ),
            ChoiceChip(
              label: const Text('Expired'),
              selected: _status == ExpiryStatus.expired,
              onSelected: (_) => _changed(() => _status = ExpiryStatus.expired),
            ),
            ChoiceChip(
              label: const Text('Expiring soon'),
              selected: _status == ExpiryStatus.expiringSoon,
              onSelected: (_) =>
                  _changed(() => _status = ExpiryStatus.expiringSoon),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<int>(
                key: ValueKey('days-$_days'),
                initialValue: _days,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Look ahead',
                  isDense: true,
                ),
                items: [
                  for (final d in _windows)
                    DropdownMenuItem(value: d, child: Text('Next $d days')),
                ],
                onChanged: (d) => _changed(() => _days = d ?? _days),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ListenableBuilder(listenable: _controller, builder: _content),
      ],
    );
  }

  Widget _content(BuildContext context, Widget? _) {
    switch (_controller.phase) {
      case LoadPhase.loading:
        return const LoadingView(label: 'Loading expiries…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load expiries',
          message: _controller.error ?? 'Something went wrong.',
          onRetry: _controller.load,
        );
      case LoadPhase.ready:
        break;
    }
    final items = _controller.data ?? const <ExpiryItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.error != null)
          RefreshErrorBanner(
            message: _controller.error!,
            onRetry: _controller.load,
          ),
        if (items.isEmpty)
          EmptyView(
            icon: Icons.verified_outlined,
            title: _status == ExpiryStatus.expired
                ? 'Nothing has expired'
                : 'Nothing needs attention',
            message:
                'No documents or licences are '
                '${_status == ExpiryStatus.expired ? 'expired' : 'expired or expiring in the next $_days days'}.',
          )
        else
          RecordList(rows: [for (final i in items) expiryRow(context, i)]),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            '${items.length} ${items.length == 1 ? 'item' : 'items'}. '
            'Out-of-service (inactive) vehicles and drivers are not listed.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// A row for one expiry item, used on this screen and on the dashboard.
Widget expiryRow(BuildContext context, ExpiryItem item) => RecordRow(
  accent: expiryColor(item.status),
  title: item.title,
  details: [
    '${item.kind == ExpiryKind.vehicleDocument ? 'Vehicle' : 'Driver'} '
        '${item.subject} · ${displayDate(item.expiryDate)}',
  ],
  badges: [
    ExpiryBadge(
      status: item.status,
      daysRemaining: item.daysRemaining,
      date: item.expiryDate,
    ),
  ],
  onTap: () => openExpiryItem(context, item),
);
