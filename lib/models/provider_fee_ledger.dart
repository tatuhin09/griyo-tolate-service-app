import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/validation/numeric_policy.dart';

enum ProviderFeeTransactionType {
  topUpCredit,
  commissionReserve,
  commissionRelease,
  commissionCharge,
  adjustment,
  refund,
  unknown,
}

extension ProviderFeeTransactionTypeX on ProviderFeeTransactionType {
  String get value {
    switch (this) {
      case ProviderFeeTransactionType.topUpCredit:
        return 'topup_credit';
      case ProviderFeeTransactionType.commissionReserve:
        return 'commission_reserve';
      case ProviderFeeTransactionType.commissionRelease:
        return 'commission_release';
      case ProviderFeeTransactionType.commissionCharge:
        return 'commission_charge';
      case ProviderFeeTransactionType.adjustment:
        return 'adjustment';
      case ProviderFeeTransactionType.refund:
        return 'refund';
      case ProviderFeeTransactionType.unknown:
        return 'unknown';
    }
  }

  String get label {
    switch (this) {
      case ProviderFeeTransactionType.topUpCredit:
        return 'Top-up';
      case ProviderFeeTransactionType.commissionReserve:
        return 'Commission Reserved';
      case ProviderFeeTransactionType.commissionRelease:
        return 'Reservation Released';
      case ProviderFeeTransactionType.commissionCharge:
        return 'Griyo Fee';
      case ProviderFeeTransactionType.adjustment:
        return 'Adjustment';
      case ProviderFeeTransactionType.refund:
        return 'Refund';
      case ProviderFeeTransactionType.unknown:
        return 'Transaction';
    }
  }

  static ProviderFeeTransactionType fromValue(dynamic value) {
    switch (value?.toString()) {
      case 'topup_credit':
        return ProviderFeeTransactionType.topUpCredit;
      case 'commission_reserve':
        return ProviderFeeTransactionType.commissionReserve;
      case 'commission_release':
        return ProviderFeeTransactionType.commissionRelease;
      case 'commission_charge':
        return ProviderFeeTransactionType.commissionCharge;
      case 'adjustment':
        return ProviderFeeTransactionType.adjustment;
      case 'refund':
        return ProviderFeeTransactionType.refund;
      default:
        return ProviderFeeTransactionType.unknown;
    }
  }
}

class ProviderFeeAccount {
  const ProviderFeeAccount({
    required this.providerId,
    required this.currency,
    required this.availableBalance,
    required this.reservedBalance,
    required this.lifetimeTopUp,
    required this.lifetimeFeesPaid,
    required this.lifetimeReleased,
    required this.updatedAt,
  });

  final String providerId;
  final String currency;

  final double availableBalance;
  final double reservedBalance;

  final double lifetimeTopUp;
  final double lifetimeFeesPaid;
  final double lifetimeReleased;

  final DateTime? updatedAt;

  double get totalBalance => availableBalance + reservedBalance;

  factory ProviderFeeAccount.empty(String providerId) {
    return ProviderFeeAccount(
      providerId: providerId,
      currency: 'BDT',
      availableBalance: 0,
      reservedBalance: 0,
      lifetimeTopUp: 0,
      lifetimeFeesPaid: 0,
      lifetimeReleased: 0,
      updatedAt: null,
    );
  }

  factory ProviderFeeAccount.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};

    return ProviderFeeAccount(
      providerId: (data['providerId'] ?? doc.id).toString(),
      currency: (data['currency'] ?? 'BDT').toString(),
      availableBalance: _money(data['availableBalance']),
      reservedBalance: _money(data['reservedBalance']),
      lifetimeTopUp: _money(data['lifetimeTopUp']),
      lifetimeFeesPaid: _money(data['lifetimeFeesPaid']),
      lifetimeReleased: _money(data['lifetimeReleased']),
      updatedAt: _date(data['updatedAt']),
    );
  }
}

class ProviderFeeTransaction {
  const ProviderFeeTransaction({
    required this.id,
    required this.providerId,
    required this.type,
    required this.amount,
    required this.currency,
    required this.status,
    required this.requestId,
    required this.topUpIntentId,
    required this.note,
    required this.availableBalanceAfter,
    required this.reservedBalanceAfter,
    required this.createdAt,
  });

  final String id;
  final String providerId;

  final ProviderFeeTransactionType type;
  final double amount;
  final String currency;
  final String status;

  final String? requestId;
  final String? topUpIntentId;
  final String note;

  final double? availableBalanceAfter;
  final double? reservedBalanceAfter;

  final DateTime? createdAt;

  bool get isCredit {
    return type == ProviderFeeTransactionType.topUpCredit ||
        type == ProviderFeeTransactionType.commissionRelease ||
        type == ProviderFeeTransactionType.refund;
  }

  factory ProviderFeeTransaction.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();

    return ProviderFeeTransaction(
      id: doc.id,
      providerId: (data['providerId'] ?? '').toString(),
      type: ProviderFeeTransactionTypeX.fromValue(data['type']),
      amount: _money(data['amount']),
      currency: (data['currency'] ?? 'BDT').toString(),
      status: (data['status'] ?? 'posted').toString(),
      requestId: _nullableText(data['requestId']),
      topUpIntentId: _nullableText(data['topUpIntentId']),
      note: (data['note'] ?? '').toString(),
      availableBalanceAfter: data['availableBalanceAfter'] == null
          ? null
          : _money(data['availableBalanceAfter']),
      reservedBalanceAfter: data['reservedBalanceAfter'] == null
          ? null
          : _money(data['reservedBalanceAfter']),
      createdAt: _date(data['createdAt']),
    );
  }
}

class ProviderTopUpIntent {
  const ProviderTopUpIntent({
    required this.id,
    required this.providerId,
    required this.amount,
    required this.currency,
    required this.status,
    required this.paymentProvider,
    required this.paymentReference,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String providerId;

  final double amount;
  final String currency;

  final String status;
  final String? paymentProvider;
  final String? paymentReference;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPending => status == 'pending' || status == 'payment_pending';

  bool get isPaid => status == 'paid' || status == 'credited';

  bool get isFailed =>
      status == 'failed' || status == 'expired' || status == 'cancelled';

  factory ProviderTopUpIntent.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();

    return ProviderTopUpIntent(
      id: doc.id,
      providerId: (data['providerId'] ?? '').toString(),
      amount: _money(data['amount']),
      currency: (data['currency'] ?? 'BDT').toString(),
      status: (data['status'] ?? 'pending').toString(),
      paymentProvider: _nullableText(data['paymentProvider']),
      paymentReference: _nullableText(data['paymentReference']),
      createdAt: _date(data['createdAt']),
      updatedAt: _date(data['updatedAt']),
    );
  }
}

double _money(dynamic value) => NumericPolicy.finiteOrZero(value);

DateTime? _date(dynamic value) {
  if (value is Timestamp) {
    return value.toDate();
  }

  if (value is DateTime) {
    return value;
  }

  return null;
}

String? _nullableText(dynamic value) {
  final text = value?.toString().trim();

  if (text == null || text.isEmpty) {
    return null;
  }

  return text;
}
