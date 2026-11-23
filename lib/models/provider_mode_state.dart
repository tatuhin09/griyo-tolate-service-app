/// Identity (owner, agent, etc.) is independent of provider capability.
/// Explicit off flags always override historical roles.
class ProviderModeState {
  const ProviderModeState({required this.enabled, required this.hasAccount});

  final bool enabled;
  final bool hasAccount;

  String get entryLabel => enabled
      ? 'Provider Center'
      : hasAccount
      ? 'Resume Provider'
      : 'Offer Services';

  factory ProviderModeState.fromMap(Map<String, dynamic> data) {
    final flag = data['providerModeEnabled'];
    final meta = data['serviceProvider'];
    final nestedFlag = meta is Map ? meta['enabled'] : null;
    final roles = data['roles'];
    final historicalRole =
        roles is Iterable && roles.contains('service_provider');
    final enabled = flag is bool
        ? flag
        : nestedFlag is bool
        ? nestedFlag
        : historicalRole;

    return ProviderModeState(
      enabled: enabled,
      hasAccount: enabled || historicalRole || nestedFlag is bool,
    );
  }
}
