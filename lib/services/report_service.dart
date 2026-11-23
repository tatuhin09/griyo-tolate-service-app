import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/backend/backend_bootstrap.dart';
import '../core/backend/native_supabase_auth.dart';
import 'auth_service.dart';

enum ReportTarget {
  property('property'),
  lookingFor('looking_for'),
  service('service'),
  profile('user_profile'),
  provider('service_provider'),
  chat('chat');

  const ReportTarget(this.value);
  final String value;
}

enum ReportReason { fraud, incorrect, spam, inappropriate, unavailable, other }

class ReportService {
  static final _functions = FirebaseFunctions.instanceFor(
    region: 'asia-south1',
  );

  static Query<Map<String, dynamic>> reports() {
    final uid = AuthService.uid;
    if (uid == null) throw StateError('Sign in to view reports.');
    return FirebaseFirestore.instance
        .collection('reports')
        .where('reporterUserId', isEqualTo: uid)
        .orderBy('createdAt', descending: true);
  }

  static Future<bool> submit({
    required ReportTarget target,
    required String targetId,
    required ReportReason reason,
    required String details,
    String? messageId,
  }) async {
    if (NativeSupabaseAuth.enabled) {
      return BackendBootstrap.client.rpc<bool>(
        'submit_griyo_report',
        params: {
          'report_kind': target.value,
          'subject_id': targetId,
          'reason_code': reason.name,
          'report_details': details.trim(),
          'selected_message': messageId,
        },
      );
    }
    final result = await _functions
        .httpsCallable('submitGriyoReport')
        .call<Map<String, dynamic>>({
          'kind': target.value,
          'targetId': targetId,
          'reason': reason.name,
          'details': details.trim(),
          'messageId': ?messageId,
        });
    return result.data['duplicate'] == true;
  }

  static bool isModerationHold(Object error) =>
      error is PostgrestException && error.code == 'G0001';

  static const reportPageSize = 25;

  static Future<List<Map<String, dynamic>>> supabaseReportPage({
    Map<String, dynamic>? before,
  }) async {
    final uid = NativeSupabaseAuth.profileId;
    if (uid == null) {
      throw StateError('Report access unavailable.');
    }
    var query = BackendBootstrap.client
        .from('griyo_reports')
        .select()
        .eq('reporter_id', uid);
    if (before != null) {
      final created = before['created_at'] as String;
      final id = before['id'] as String;
      query = query.or(
        'created_at.lt.$created,and(created_at.eq.$created,id.lt.$id)',
      );
    }
    return query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(reportPageSize);
  }

  static Stream<List<Map<String, dynamic>>> watchSupabaseReport(String id) =>
      BackendBootstrap.client
          .from('griyo_reports')
          .stream(primaryKey: ['id'])
          .eq('id', id);
}
