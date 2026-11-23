import 'dart:io';

import 'package:tolet_app/models/provider_mode_state.dart';

// Run with: dart tool/check_provider_mode_state.dart
// No Firebase credentials, emulator, or Flutter bindings are needed.
void main() {
  final cases = <(String, Map<String, dynamic>, bool, String)>[
    ('new customer', {}, false, 'Offer Services'),
    (
      'default off is not provider history',
      {'providerModeEnabled': false},
      false,
      'Offer Services',
    ),
    (
      'owner identity alone',
      {'professionalType': 'property_owner'},
      false,
      'Offer Services',
    ),
    (
      'legacy provider',
      {
        'roles': ['customer', 'service_provider'],
      },
      true,
      'Provider Center',
    ),
    (
      'paused overrides legacy role',
      {
        'providerModeEnabled': false,
        'roles': ['customer', 'service_provider'],
        'serviceProvider': {'enabled': true},
      },
      false,
      'Resume Provider',
    ),
    (
      'legacy nested off overrides role',
      {
        'roles': ['service_provider'],
        'serviceProvider': {'enabled': false},
      },
      false,
      'Resume Provider',
    ),
    (
      'customer workspace keeps availability',
      {'providerModeEnabled': true, 'activeMode': 'customer'},
      true,
      'Provider Center',
    ),
    (
      'provider workspace cannot undo pause',
      {
        'providerModeEnabled': false,
        'roles': ['service_provider'],
        'activeMode': 'service_provider',
      },
      false,
      'Resume Provider',
    ),
    (
      'resume uses explicit on',
      {
        'providerModeEnabled': true,
        'serviceProvider': {'enabled': false},
      },
      true,
      'Provider Center',
    ),
    (
      'bad legacy values do not grant provider',
      {'roles': 'service_provider', 'serviceProvider': 'true'},
      false,
      'Offer Services',
    ),
  ];

  for (final (name, data, enabled, label) in cases) {
    final result = ProviderModeState.fromMap(data);
    if (result.enabled != enabled || result.entryLabel != label) {
      throw StateError(
        '$name: expected $enabled / $label; got ${result.enabled} / ${result.entryLabel}',
      );
    }
  }
  stdout.writeln('PASS: ${cases.length} provider mode regression cases.');
}
