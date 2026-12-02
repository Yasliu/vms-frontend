import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_header.dart';
import 'assignments_section.dart';
import 'documents_section.dart';
import 'maintenance_section.dart';
import 'route_args.dart';

/// A page with a header and one section, shared by the simple list screens.
class _SectionScreen extends StatelessWidget {
  const _SectionScreen({
    required this.title,
    required this.subtitle,
    required this.section,
  });

  final String title;
  final String subtitle;
  final Widget section;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListView(
      padding: EdgeInsets.all(Breakpoints.pagePadding(width)),
      children: [
        FadeSlideIn(
          child: PageHeader(title: title, subtitle: subtitle),
        ),
        const SizedBox(height: AppSpacing.lg),
        section,
      ],
    );
  }
}

class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key, this.args});

  final DocumentsArgs? args;

  @override
  Widget build(BuildContext context) => _SectionScreen(
    title: 'Documents',
    subtitle: 'Registration, insurance and other vehicle documents',
    section: DocumentsSection(initialExpiry: args?.expiryStatus),
  );
}

class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key, this.args});

  final MaintenanceArgs? args;

  @override
  Widget build(BuildContext context) => _SectionScreen(
    title: 'Maintenance',
    subtitle: 'Services, repairs and inspections across the fleet',
    section: MaintenanceSection(
      initialStatus: args?.status,
      initialOverdue: args?.overdue,
    ),
  );
}

class AssignmentsScreen extends StatelessWidget {
  const AssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context) => const _SectionScreen(
    title: 'Assignments',
    subtitle: 'Which driver is driving which vehicle',
    section: AssignmentsSection(),
  );
}
