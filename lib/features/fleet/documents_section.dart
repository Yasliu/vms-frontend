import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/format/sizes.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/state_views.dart';
import '../../models/fleet/expiry_status.dart';
import '../../models/fleet/vehicle_document.dart';
import 'document_dialog.dart';
import 'fleet_services.dart';
import 'paged_controller.dart';
import 'sort_options.dart';
import 'status_style.dart';
import 'widgets/dialog_support.dart';
import 'widgets/fleet_widgets.dart';
import 'widgets/toolbar_and_pickers.dart';

/// Searchable, filterable list of vehicle documents with add, edit and delete.
/// Shows every vehicle's documents, or just one vehicle's when [vehicleId] is set.
class DocumentsSection extends StatefulWidget {
  const DocumentsSection({
    super.key,
    this.vehicleId,
    this.vehicleNumber,
    this.initialExpiry,
  });

  final int? vehicleId;
  final String? vehicleNumber;
  final ExpiryStatus? initialExpiry;

  @override
  State<DocumentsSection> createState() => _DocumentsSectionState();
}

class _DocumentsSectionState extends State<DocumentsSection> {
  late final PagedController<VehicleDocument> _controller;
  late final FleetServices _fleet;
  String _query = '';
  DocumentType? _type;
  ExpiryStatus? _expiry;
  String _sort = documentSorts.first.value;
  final _deleting = <int>{};

  bool get _hasFilters =>
      _query.trim().isNotEmpty || _type != null || _expiry != null;

  @override
  void initState() {
    super.initState();
    _fleet = FleetScope.of(context);
    _expiry = widget.initialExpiry;
    _controller = PagedController<VehicleDocument>(
      (page, size) => _fleet.documents.list(
        vehicleId: widget.vehicleId,
        type: _type,
        expiryStatus: _expiry,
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

  void _reloadIfMounted() {
    if (mounted) _controller.load();
  }

  final _opening = <int>{};

  /// Fetches the file from the server (it needs the bearer token, so it cannot
  /// be a plain link) and then shows it or saves it.
  Future<void> _openFile(VehicleDocument d, {required bool download}) async {
    if (_opening.contains(d.id)) return;
    setState(() => _opening.add(d.id));
    try {
      final bytes = await _fleet.documents.downloadFile(d.id);
      final name = d.fileName ?? 'document';
      final type = d.fileContentType ?? 'application/octet-stream';
      if (download) {
        await _fleet.files.save(name, type, bytes);
      } else {
        await _fleet.files.view(name, type, bytes);
      }
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(context, 'Could not open the file. ${e.message}');
        // The file may have been removed by someone else.
        _controller.load();
      }
    } finally {
      if (mounted) setState(() => _opening.remove(d.id));
    }
  }

  Future<void> _add() async {
    final saved = await showDocumentDialog(
      context,
      vehicleId: widget.vehicleId,
      vehicleNumber: widget.vehicleNumber,
      onPersisted: _reloadIfMounted,
    );
    if (saved == null || !mounted) return;
    showSuccess(context, '${saved.displayTitle} added');
    _controller.load();
  }

  Future<void> _edit(VehicleDocument document) async {
    final saved = await showDocumentDialog(
      context,
      document: document,
      onPersisted: _reloadIfMounted,
    );
    if (saved == null || !mounted) return;
    showSuccess(context, '${saved.displayTitle} updated');
    _controller.load();
  }

  Future<void> _delete(VehicleDocument document) async {
    if (_deleting.contains(document.id)) return;
    final confirmed = await confirmDialog(
      context,
      title: 'Delete this document?',
      message:
          '${document.displayTitle} for ${document.vehicleNumber} will be removed.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting.add(document.id));
    try {
      await _fleet.documents.delete(document.id);
      if (!mounted) return;
      showSuccess(context, '${document.displayTitle} deleted');
      await _controller.load();
    } on ApiException catch (e) {
      if (mounted) {
        showFailure(context, 'Could not delete the document. ${e.message}');
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(document.id));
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
                label: 'Search documents',
                hint: widget.vehicleId == null
                    ? 'Number, title or vehicle'
                    : 'Number or title',
                onChanged: (v) => _filtersChanged(() => _query = v),
              ),
              FilterDropdown<DocumentType>(
                label: 'Type',
                allLabel: 'All types',
                value: _type,
                options: {for (final t in DocumentType.values) t: t.label},
                onChanged: (v) => _filtersChanged(() => _type = v),
              ),
              FilterDropdown<ExpiryStatus>(
                label: 'Expiry',
                allLabel: 'Any expiry state',
                value: _expiry,
                options: {for (final s in ExpiryStatus.values) s: s.label},
                onChanged: (v) => _filtersChanged(() => _expiry = v),
              ),
              SortDropdown(
                options: documentSorts,
                value: _sort,
                onChanged: (v) => _filtersChanged(() => _sort = v),
              ),
            ],
          ),
          action: AppButton(
            label: 'Add document',
            icon: Icons.note_add_outlined,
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
        return const LoadingView(label: 'Loading documents…');
      case LoadPhase.failed:
        return ErrorView(
          title: 'Could not load documents',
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
            icon: _hasFilters ? Icons.search_off : Icons.description_outlined,
            title: _hasFilters
                ? 'No documents match your filters'
                : 'No documents yet',
            message: _hasFilters
                ? 'Try a different search or clear the filters.'
                : 'Add insurance, registration and other documents to track '
                      'when they expire.',
            actionLabel: _hasFilters ? 'Clear filters' : 'Add document',
            actionIcon: _hasFilters
                ? Icons.filter_alt_off_outlined
                : Icons.note_add_outlined,
            onAction: _hasFilters
                ? () => _filtersChanged(() {
                    _query = '';
                    _type = null;
                    _expiry = null;
                  })
                : _add,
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
          noun: 'documents',
        ),
      ],
    );
  }

  Widget _row(VehicleDocument d) {
    final busy = _deleting.contains(d.id);
    final dates = [
      if (d.issueDate != null) 'Issued ${displayDate(d.issueDate!)}',
      if (d.expiryDate != null) 'Expires ${displayDate(d.expiryDate!)}',
    ].join(' · ');
    return Opacity(
      opacity: busy ? 0.55 : 1,
      child: RecordRow(
        accent: expiryColor(d.expiryStatus),
        title: d.type == DocumentType.other || d.title == null
            ? d.displayTitle
            : '${d.type.label} · ${d.title}',
        details: [
          if (widget.vehicleId == null) 'Vehicle ${d.vehicleNumber}',
          if (d.documentNumber != null) 'No. ${d.documentNumber}',
          dates,
          if (d.hasFile)
            'File: ${d.fileName} · ${describeBytes(d.fileSize ?? 0)}',
          if (d.notes != null) d.notes!,
        ],
        badges: [
          ExpiryBadge(
            status: d.expiryStatus,
            daysRemaining: d.daysRemaining,
            date: d.expiryDate,
          ),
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
                if (d.hasFile) ...[
                  IconButton(
                    tooltip: 'View file of ${d.displayTitle}',
                    onPressed: _opening.contains(d.id)
                        ? null
                        : () => _openFile(d, download: false),
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                  IconButton(
                    tooltip: 'Download file of ${d.displayTitle}',
                    onPressed: _opening.contains(d.id)
                        ? null
                        : () => _openFile(d, download: true),
                    icon: const Icon(Icons.download_outlined),
                  ),
                ],
                IconButton(
                  tooltip: 'Edit ${d.displayTitle}',
                  onPressed: () => _edit(d),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete ${d.displayTitle}',
                  onPressed: () => _delete(d),
                  color: Theme.of(context).colorScheme.error,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
      ),
    );
  }
}
