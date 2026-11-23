import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/validation/numeric_policy.dart';
import '../models/provider_fee_ledger.dart';
import 'auth_service.dart';

class ProviderCommissionPreview {
  const ProviderCommissionPreview({
    required this.jobAmount,
    required this.rate,
    required this.commission,
  });

  final double jobAmount;
  final double rate;
  final double commission;

  String get rateLabel =>
      '${(rate * 100).toStringAsFixed(rate * 100 == (rate * 100).roundToDouble() ? 0 : 1)}%';
}

class ProviderFeeService {
  ProviderFeeService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static String get _uid {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      throw Exception('Please sign in to continue.');
    }

    return uid;
  }

  static DocumentReference<Map<String, dynamic>> accountRefFor(
    String providerId,
  ) {
    return _firestore.collection('provider_fee_accounts').doc(providerId);
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> accountStream() {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return accountRefFor(uid).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> transactionStream({
    int limit = 30,
  }) {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return accountRefFor(uid)
        .collection('transactions')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> topUpIntentStream({
    int limit = 10,
  }) {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    // No orderBy is used intentionally, so the basic query
    // does not require a composite index.
    return _firestore
        .collection('provider_topup_intents')
        .where('providerId', isEqualTo: uid)
        .limit(limit)
        .snapshots();
  }

  /// Safe client action:
  /// this creates a *pending intent only*.
  ///
  /// It never credits the provider balance.
  /// A trusted payment backend must:
  /// 1. create/verify the real payment,
  /// 2. mark the intent paid,
  /// 3. write the immutable ledger credit,
  /// 4. update the fee account atomically.
  static Future<String> createTopUpIntent({required double amount}) async {
    final uid = _uid;

    if (!NumericPolicy.isFinite(amount)) {
      throw Exception('Enter a valid top-up amount.');
    }

    if (amount < 100) {
      throw Exception('Minimum top-up amount is ৳100.');
    }

    if (amount > 100000) {
      throw Exception('For larger top-ups, contact Griyo support.');
    }

    final ref = _firestore.collection('provider_topup_intents').doc();

    await ref.set({
      'intentId': ref.id,
      'providerId': uid,
      'amount': amount,
      'currency': 'BDT',
      'status': 'pending',
      'paymentProvider': null,
      'paymentReference': null,
      'paymentUrl': null,
      'creditedTransactionId': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return ref.id;
  }

  static ProviderFeeAccount parseAccount(
    DocumentSnapshot<Map<String, dynamic>>? doc,
  ) {
    final uid = AuthService.uid?.trim() ?? '';

    if (doc == null || !doc.exists) {
      return ProviderFeeAccount.empty(uid);
    }

    return ProviderFeeAccount.fromDocument(doc);
  }

  static List<ProviderFeeTransaction> parseTransactions(
    QuerySnapshot<Map<String, dynamic>>? snapshot,
  ) {
    if (snapshot == null) {
      return const [];
    }

    return snapshot.docs.map(ProviderFeeTransaction.fromDocument).toList();
  }

  static List<ProviderTopUpIntent> parseTopUpIntents(
    QuerySnapshot<Map<String, dynamic>>? snapshot,
  ) {
    if (snapshot == null) {
      return const [];
    }

    final result = snapshot.docs.map(ProviderTopUpIntent.fromDocument).toList();

    result.sort((a, b) {
      final aDate =
          a.updatedAt ?? a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

      final bDate =
          b.updatedAt ?? b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

      return bDate.compareTo(aDate);
    });

    return result;
  }

  static ProviderCommissionPreview previewCommission(double acceptedJobAmount) {
    if (!NumericPolicy.isPositiveFinite(acceptedJobAmount)) {
      return const ProviderCommissionPreview(
        jobAmount: 0,
        rate: 0,
        commission: 0,
      );
    }

    final rate = commissionRate(acceptedJobAmount);

    return ProviderCommissionPreview(
      jobAmount: acceptedJobAmount,
      rate: rate,
      commission: acceptedJobAmount * rate,
    );
  }

  static double commissionRate(double acceptedJobAmount) {
    if (!NumericPolicy.isPositiveFinite(acceptedJobAmount)) {
      return 0;
    }

    if (acceptedJobAmount <= 2000) {
      return .12;
    }

    if (acceptedJobAmount <= 10000) {
      return .10;
    }

    if (acceptedJobAmount <= 50000) {
      return .07;
    }

    return .05;
  }

  static bool canReserve({
    required ProviderFeeAccount account,
    required double acceptedJobAmount,
  }) {
    final preview = previewCommission(acceptedJobAmount);

    return account.availableBalance >= preview.commission;
  }

  static double missingCredit({
    required ProviderFeeAccount account,
    required double acceptedJobAmount,
  }) {
    final preview = previewCommission(acceptedJobAmount);

    final missing = preview.commission - account.availableBalance;

    return missing <= 0 ? 0 : missing;
  }

  /// IMPORTANT:
  ///
  /// Reserve, release and final commission charge are
  /// intentionally NOT exposed as client Firestore writes.
  ///
  /// Those operations must be done by a trusted backend
  /// transaction after checking:
  /// - authenticated provider/customer identities,
  /// - current request status,
  /// - accepted final quote,
  /// - sufficient available fee credit,
  /// - idempotency key / request id,
  /// - whether the commission was already reserved/charged.
}
