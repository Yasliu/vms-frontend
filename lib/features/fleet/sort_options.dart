/// One way to order a list: a label for people and the `sort` value the API
/// understands (`property,direction[,ignorecase]`).
class SortOption {
  const SortOption(this.label, this.value);

  final String label;
  final String value;
}

const vehicleSorts = [
  SortOption('Vehicle number A–Z', 'vehicleNumber,asc'),
  SortOption('Vehicle number Z–A', 'vehicleNumber,desc'),
  SortOption('Company A–Z', 'company,asc,ignorecase'),
  SortOption('Type A–Z', 'type,asc,ignorecase'),
  SortOption('Status', 'status,asc'),
  SortOption('Newest registered', 'id,desc'),
  SortOption('Oldest registered', 'id,asc'),
];

const driverSorts = [
  SortOption('Name A–Z', 'fullName,asc,ignorecase'),
  SortOption('Name Z–A', 'fullName,desc,ignorecase'),
  SortOption('Licence expires soonest', 'licenseExpiryDate,asc'),
  SortOption('Licence expires latest', 'licenseExpiryDate,desc'),
  SortOption('Licence number', 'licenseNumber,asc'),
];

const documentSorts = [
  SortOption('Expires soonest', 'expiryDate,asc'),
  SortOption('Expires latest', 'expiryDate,desc'),
  SortOption('Vehicle number', 'vehicle.vehicleNumber,asc'),
  SortOption('Type', 'type,asc'),
  SortOption('Newest added', 'id,desc'),
];

const maintenanceSorts = [
  SortOption('Newest date first', 'scheduledDate,desc'),
  SortOption('Oldest date first', 'scheduledDate,asc'),
  SortOption('Cost, high to low', 'cost,desc'),
  SortOption('Cost, low to high', 'cost,asc'),
  SortOption('Vehicle number', 'vehicle.vehicleNumber,asc'),
  SortOption('Status', 'status,asc'),
];

const assignmentSorts = [
  SortOption('Newest first', 'assignedAt,desc'),
  SortOption('Oldest first', 'assignedAt,asc'),
  SortOption('Driver A–Z', 'driver.fullName,asc'),
  SortOption('Vehicle number', 'vehicle.vehicleNumber,asc'),
];
