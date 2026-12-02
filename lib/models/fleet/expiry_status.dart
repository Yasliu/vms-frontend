/// How close an expiry date is. Computed by the server, shown the same way for
/// documents and driver licences.
enum ExpiryStatus {
  expired('Expired'),
  expiringSoon('Expiring soon'),
  valid('Valid'),
  noExpiry('No expiry');

  const ExpiryStatus(this.label);
  final String label;
}
