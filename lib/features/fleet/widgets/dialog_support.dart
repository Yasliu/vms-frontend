import 'package:material_ui/material_ui.dart';

import '../../../core/format/dates.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';

/// What the server said was wrong with a form: messages for specific fields,
/// plus one banner for anything that is not about a single field.
class FormErrors {
  Map<String, String> _fields = {};
  String? banner;

  String? field(String name) => _fields[name];

  bool get isEmpty => _fields.isEmpty && banner == null;

  /// Records [e]. Messages for fields the form does not show go in the banner
  /// so they are never lost.
  void apply(ApiException e, Set<String> shownFields) {
    _fields = {
      for (final entry in e.fieldErrors.entries)
        if (shownFields.contains(entry.key)) entry.key: entry.value,
    };
    final hidden = [
      for (final entry in e.fieldErrors.entries)
        if (!shownFields.contains(entry.key)) entry.value,
    ];
    if (e.fieldErrors.isEmpty) {
      banner = e.message;
    } else {
      banner = hidden.isEmpty ? null : hidden.join(' ');
    }
  }

  /// Editing a field clears its own server message (and the banner).
  bool clearField(String name) {
    final had = _fields.containsKey(name) || banner != null;
    _fields = {..._fields}..remove(name);
    banner = null;
    return had;
  }

  void clear() {
    _fields = {};
    banner = null;
  }
}

/// A form dialog: title, scrolling fields, an optional error banner and
/// Cancel / Save buttons that show progress while saving.
class DialogShell extends StatelessWidget {
  const DialogShell({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.saving,
    required this.onSubmit,
    required this.children,
    this.banner,
    this.canSubmit = true,
    this.width = 560,
  });

  final String title;
  final String submitLabel;
  final bool saving;
  final VoidCallback onSubmit;
  final List<Widget> children;
  final String? banner;

  /// False greys the submit button out (for example while there is nothing to choose).
  final bool canSubmit;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (banner != null)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                padding: const EdgeInsets.all(AppSpacing.md - 4),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 20,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          banner!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              children[i],
            ],
          ],
        ),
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
          onPressed: saving ? null : () => Navigator.pop(context),
        ),
        AppButton(
          label: submitLabel,
          icon: Icons.check,
          isLoading: saving,
          onPressed: canSubmit ? onSubmit : null,
        ),
      ],
    );
  }
}

/// A read-only field that opens a calendar. [value] null means "not set".
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.optional = false,
    this.errorText,
    this.helperText,
    this.firstDate,
    this.lastDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  /// Optional fields get a clear button.
  final bool optional;
  final String? errorText;
  final String? helperText;
  final DateTime? firstDate;
  final DateTime? lastDate;

  Future<void> _pick(BuildContext context) async {
    final now = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: firstDate ?? DateTime(now.year - 30),
      lastDate: lastDate ?? DateTime(now.year + 30, 12, 31),
    );
    if (picked != null) onChanged(dateOnly(picked));
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: ValueKey('$label-${value == null ? 'none' : apiDate(value!)}'),
      initialValue: value == null ? '' : displayDate(value!),
      readOnly: true,
      onTap: () => _pick(context),
      decoration: InputDecoration(
        labelText: optional ? label : '$label *',
        hintText: 'Choose a date',
        helperText: helperText,
        errorText: errorText,
        errorMaxLines: 3,
        prefixIcon: const Icon(Icons.event_outlined),
        suffixIcon: optional && value != null
            ? IconButton(
                tooltip: 'Clear $label',
                onPressed: () => onChanged(null),
                icon: const Icon(Icons.close),
              )
            : null,
      ),
    );
  }
}

/// Asks "are you sure?" and returns true only when the user confirms.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData icon = Icons.delete_outline,
  bool danger = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(
        icon,
        size: 32,
        color: danger
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
      ),
      title: Text(title),
      content: Text(message),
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
          label: confirmLabel,
          variant: danger ? AppButtonVariant.danger : AppButtonVariant.filled,
          icon: icon,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return confirmed == true;
}

void showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Errors need longer on screen than the default 4 seconds.
void showFailure(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Theme.of(context).colorScheme.error,
      duration: const Duration(seconds: 7),
    ),
  );
}
