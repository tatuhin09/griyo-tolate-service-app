import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final bootstrap = File(
    'lib/core/backend/backend_bootstrap.dart',
  ).readAsStringSync();
  final tokenProvider = File(
    'lib/core/backend/firebase_supabase_token_provider.dart',
  ).readAsStringSync();
  final migration = File(
    'supabase/migrations/202609170001_griyo_foundation.sql',
  ).readAsStringSync();

  group('Supabase foundation contract', () {
    test(
      'Firebase bridge supplies third-party tokens while native Supabase uses its own session',
      () {
        expect(
          bootstrap,
          matches(
            RegExp(
              r'accessToken:\s*NativeSupabaseAuth\.enabled\s*\?\s*null\s*:\s*FirebaseSupabaseTokenProvider\.accessToken',
            ),
          ),
        );
        expect(tokenProvider, contains('FirebaseAuth.instance.currentUser'));
        expect(tokenProvider, contains("claims?['role']"));
        expect(tokenProvider, contains('getIdTokenResult(true)'));
        expect(tokenProvider, isNot(contains('FirebaseFunctions')));
        expect(tokenProvider, isNot(contains('refreshToken')));
      },
    );

    test('public profiles do not expose authentication identifiers', () {
      final profilesStart = migration.indexOf('create table public.profiles');
      final identitiesStart = migration.indexOf(
        'create table private.profile_identities',
      );
      expect(profilesStart, greaterThanOrEqualTo(0));
      expect(identitiesStart, greaterThan(profilesStart));
      final profileBlock = migration.substring(profilesStart, identitiesStart);
      expect(profileBlock, isNot(contains('firebase_uid')));
      expect(profileBlock, isNot(contains('supabase_user_id')));
      expect(migration, contains('firebase_uid text unique'));
      expect(migration, contains('supabase_user_id uuid unique'));
    });

    test('Firebase identity bootstrap is project-bound and idempotent', () {
      expect(migration, contains('private.is_griyo_firebase_jwt()'));
      expect(migration, contains('tolet-app-724a3'));
      expect(migration, contains('public.bootstrap_my_profile'));
      expect(migration, contains('exception when unique_violation'));
      expect(migration, contains('private.current_profile_id()'));
    });

    test('private identity and client tables have RLS enabled', () {
      expect(
        migration,
        contains(
          'alter table private.profile_identities enable row level security;',
        ),
      );
      for (final table in [
        'profiles',
        'user_private',
        'property_listings',
        'saved_properties',
        'profile_follows',
      ]) {
        expect(
          migration,
          contains('alter table public.$table enable row level security;'),
        );
      }
      expect(
        migration,
        isNot(
          contains(
            'grant select on table private.profile_identities '
            'to authenticated',
          ),
        ),
      );
      expect(migration, contains('user_private_self_read'));
    });

    test('property module is spatially indexed and owner protected', () {
      expect(migration, contains('create extension if not exists postgis'));
      expect(migration, contains('property_listings_location_gist_idx'));
      expect(migration, contains('property_owner_insert'));
      expect(migration, contains('property_owner_update'));
      expect(migration, contains('property_owner_delete'));
      expect(migration, contains('nearby_property_listings'));
      expect(migration, contains('security invoker'));
    });

    test('server-owned fields are absent from authenticated grants', () {
      expect(
        migration,
        isNot(contains('phone_verified\n) on table public.user_private')),
      );
      expect(migration, contains('property_trusted_auth_restrict'));
      expect(migration, contains('grant update (\n  title,'));
      expect(
        migration,
        isNot(contains('  is_featured,\n  is_verified,\n  save_count')),
      );
    });
  });
}
