import '../backend/native_supabase_auth.dart';
import 'firebase_property_repository.dart';
import 'property_repository.dart';
import 'supabase_property_repository.dart';

class PropertyRepositories {
  PropertyRepositories._();

  static const String _backend = String.fromEnvironment(
    'GRIYO_PROPERTY_BACKEND',
    defaultValue: 'firebase',
  );

  static final PropertyRepository _firebase = FirebasePropertyRepository();

  static final _supabase = SupabasePropertyRepository();

  static bool get usesSupabase =>
      NativeSupabaseAuth.enabled || _backend.trim().toLowerCase() == 'supabase';

  static PropertyRepository get current {
    if (NativeSupabaseAuth.enabled) return _supabase;
    switch (_backend.trim().toLowerCase()) {
      case 'firebase':
        return _firebase;
      case 'supabase':
        return _supabase;
      default:
        throw StateError('Unsupported GRIYO_PROPERTY_BACKEND: $_backend');
    }
  }
}
