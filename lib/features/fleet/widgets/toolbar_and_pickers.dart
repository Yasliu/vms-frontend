import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../models/vehicle.dart';
import '../../vehicles/vehicle_controller.dart';
import '../../vehicles/vehicle_scope.dart';

/// Filters on the left and the main action on the right; stacks on narrow screens.
class ListToolbar extends StatelessWidget {
  const ListToolbar({super.key, required this.filters, required this.action});

  final Widget filters;
  final Widget action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 900) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filters,
            const SizedBox(height: AppSpacing.sm + 4),
            Align(alignment: Alignment.centerLeft, child: action),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: filters),
          const SizedBox(width: AppSpacing.md),
          action,
        ],
      );
    },
  );
}

/// Chooses a vehicle from the vehicles the app has already loaded.
class VehiclePicker extends StatefulWidget {
  const VehiclePicker({
    super.key,
    required this.selectedId,
    required this.onChanged,
    this.errorText,
  });

  final int? selectedId;
  final ValueChanged<int?> onChanged;
  final String? errorText;

  @override
  State<VehiclePicker> createState() => _VehiclePickerState();
}

class _VehiclePickerState extends State<VehiclePicker> {
  late final VehicleController _vehicles;

  @override
  void initState() {
    super.initState();
    _vehicles = VehicleScope.of(context)..ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vehicles,
    builder: (context, _) {
      final List<Vehicle> all = _vehicles.vehicles;
      if (_vehicles.phase == VehicleListPhase.loading) {
        return const InputDecorator(
          decoration: InputDecoration(
            labelText: 'Vehicle *',
            prefixIcon: Icon(Icons.directions_car_outlined),
          ),
          child: Text('Loading vehicles…'),
        );
      }
      if (_vehicles.phase == VehicleListPhase.failed) {
        return InputDecorator(
          decoration: InputDecoration(
            labelText: 'Vehicle *',
            prefixIcon: const Icon(Icons.directions_car_outlined),
            errorText: 'Could not load vehicles. ${_vehicles.error ?? ''}',
          ),
          child: TextButton(
            onPressed: _vehicles.load,
            child: const Text('Try again'),
          ),
        );
      }
      return DropdownButtonFormField<int>(
        initialValue: all.any((v) => v.id == widget.selectedId)
            ? widget.selectedId
            : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Vehicle *',
          prefixIcon: const Icon(Icons.directions_car_outlined),
          errorText: widget.errorText,
          errorMaxLines: 3,
        ),
        hint: Text(all.isEmpty ? 'No vehicles yet' : 'Select a vehicle'),
        items: [
          for (final v in all)
            DropdownMenuItem(
              value: v.id,
              child: Text(
                '${v.vehicleNumber} · ${v.displayName}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: widget.onChanged,
      );
    },
  );
}
