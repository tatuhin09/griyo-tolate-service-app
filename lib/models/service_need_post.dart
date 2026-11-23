import 'package:cloud_firestore/cloud_firestore.dart';

enum ServiceNeedBudgetType { needQuote, approximate }

extension ServiceNeedBudgetTypeX on ServiceNeedBudgetType {
  String get value {
    switch (this) {
      case ServiceNeedBudgetType.needQuote:
        return 'need_quote';
      case ServiceNeedBudgetType.approximate:
        return 'approximate';
    }
  }

  String get label {
    switch (this) {
      case ServiceNeedBudgetType.needQuote:
        return 'Need Quote';
      case ServiceNeedBudgetType.approximate:
        return 'Approx. Budget';
    }
  }

  static ServiceNeedBudgetType fromValue(dynamic value) {
    return value?.toString() == 'approximate'
        ? ServiceNeedBudgetType.approximate
        : ServiceNeedBudgetType.needQuote;
  }
}

enum ServiceNeedStatus {
  open,
  offerLimitReached,
  providerSelected,
  booking,
  cancelled,
  closed,
}

extension ServiceNeedStatusX on ServiceNeedStatus {
  String get value {
    switch (this) {
      case ServiceNeedStatus.open:
        return 'open';
      case ServiceNeedStatus.offerLimitReached:
        return 'offer_limit_reached';
      case ServiceNeedStatus.providerSelected:
        return 'provider_selected';
      case ServiceNeedStatus.booking:
        return 'booking';
      case ServiceNeedStatus.cancelled:
        return 'cancelled';
      case ServiceNeedStatus.closed:
        return 'closed';
    }
  }

  String get label {
    switch (this) {
      case ServiceNeedStatus.open:
        return 'Open';
      case ServiceNeedStatus.offerLimitReached:
        return 'Offers Received';
      case ServiceNeedStatus.providerSelected:
        return 'Provider Selected';
      case ServiceNeedStatus.booking:
        return 'Booking';
      case ServiceNeedStatus.cancelled:
        return 'Cancelled';
      case ServiceNeedStatus.closed:
        return 'Closed';
    }
  }

  static ServiceNeedStatus fromValue(dynamic value) {
    switch (value?.toString()) {
      case 'offer_limit_reached':
        return ServiceNeedStatus.offerLimitReached;
      case 'provider_selected':
        return ServiceNeedStatus.providerSelected;
      case 'booking':
        return ServiceNeedStatus.booking;
      case 'cancelled':
        return ServiceNeedStatus.cancelled;
      case 'closed':
        return ServiceNeedStatus.closed;
      default:
        return ServiceNeedStatus.open;
    }
  }
}

class ServiceNeedPost {
  const ServiceNeedPost({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhotoUrl,
    required this.categoryId,
    required this.categoryTitle,
    required this.title,
    required this.description,
    required this.imageUrls,
    required this.area,
    required this.budgetType,
    required this.budgetMin,
    required this.budgetMax,
    required this.preferredDate,
    required this.preferredTime,
    required this.urgent,
    required this.atHomeService,
    required this.status,
    required this.visibility,
    required this.offerCount,
    required this.maxOffers,
    required this.selectedProviderId,
    required this.sourceDirectRequestId,
    required this.createdAt,
    required this.updatedAt,
    required this.raw,
  });

  final String id;
  final String customerId;
  final String customerName;
  final String? customerPhotoUrl;

  final String categoryId;
  final String categoryTitle;

  final String title;
  final String description;
  final List<String> imageUrls;

  final String area;

  final ServiceNeedBudgetType budgetType;
  final double? budgetMin;
  final double? budgetMax;

  final DateTime? preferredDate;
  final String preferredTime;

  final bool urgent;
  final bool atHomeService;

  final ServiceNeedStatus status;
  final String visibility;

  final int offerCount;
  final int maxOffers;

  final String? selectedProviderId;
  final String? sourceDirectRequestId;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  final Map<String, dynamic> raw;

  bool get isOpen =>
      status == ServiceNeedStatus.open ||
      status == ServiceNeedStatus.offerLimitReached;

  bool get canReceiveOffers =>
      status == ServiceNeedStatus.open && offerCount < maxOffers;

  String get budgetLabel {
    if (budgetType == ServiceNeedBudgetType.needQuote) {
      return 'Need Quote';
    }

    final min = budgetMin;
    final max = budgetMax;

    if (min == null && max == null) {
      return 'Approx. Budget';
    }

    if (min != null && max != null) {
      if (min == max) {
        return '৳${_formatMoney(min)}';
      }

      return '৳${_formatMoney(min)}–${_formatMoney(max)}';
    }

    if (min != null) {
      return 'From ৳${_formatMoney(min)}';
    }

    return 'Up to ৳${_formatMoney(max!)}';
  }

  factory ServiceNeedPost.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return ServiceNeedPost.fromMap(
      doc.id,
      doc.data() ?? const <String, dynamic>{},
    );
  }

  factory ServiceNeedPost.fromMap(String id, Map<String, dynamic> data) {
    final budget = _map(data['budget']);
    final schedule = _map(data['schedule']);

    return ServiceNeedPost(
      id: id,
      customerId: _text(data['customerId']),
      customerName: _text(data['customerName'], fallback: 'Griyo Customer'),
      customerPhotoUrl: _nullableText(data['customerPhotoUrl']),
      categoryId: _text(data['categoryId']),
      categoryTitle: _text(data['categoryTitle'], fallback: 'Home Service'),
      title: _text(data['title'], fallback: 'Service Needed'),
      description: _text(data['description']),
      imageUrls: _stringList(data['imageUrls']),
      area: _text(data['area']),
      budgetType: ServiceNeedBudgetTypeX.fromValue(
        budget['type'] ?? data['budgetType'],
      ),
      budgetMin: _nullableNumber(budget['min'] ?? data['budgetMin']),
      budgetMax: _nullableNumber(budget['max'] ?? data['budgetMax']),
      preferredDate: _date(schedule['preferredDate'] ?? data['preferredDate']),
      preferredTime: _text(
        schedule['preferredTime'] ?? data['preferredTime'],
        fallback: 'Flexible',
      ),
      urgent: data['urgent'] == true,
      atHomeService: data['atHomeService'] != false,
      status: ServiceNeedStatusX.fromValue(data['status']),
      visibility: _text(data['visibility'], fallback: 'matched_providers'),
      offerCount: _int(data['offerCount']),
      maxOffers: _int(data['maxOffers'], fallback: 5),
      selectedProviderId: _nullableText(data['selectedProviderId']),
      sourceDirectRequestId: _nullableText(data['sourceDirectRequestId']),
      createdAt: _date(data['createdAt']),
      updatedAt: _date(data['updatedAt']),
      raw: data,
    );
  }
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map<String, dynamic>) {
    return value;
  }

  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }

  return const <String, dynamic>{};
}

String _text(dynamic value, {String fallback = ''}) {
  final result = value?.toString().trim() ?? '';
  return result.isEmpty ? fallback : result;
}

String? _nullableText(dynamic value) {
  final result = value?.toString().trim();

  if (result == null || result.isEmpty) {
    return null;
  }

  return result;
}

double? _nullableNumber(dynamic value) {
  if (value == null) return null;

  if (value is num) {
    return value.toDouble();
  }

  return double.tryParse(value.toString().replaceAll(',', '').trim());
}

int _int(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();

  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

DateTime? _date(dynamic value) {
  if (value is Timestamp) {
    return value.toDate();
  }

  if (value is DateTime) {
    return value;
  }

  return null;
}

List<String> _stringList(dynamic value) {
  if (value is! Iterable) {
    return const [];
  }

  return value
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList();
}

String _formatMoney(double amount) {
  if (amount == amount.roundToDouble()) {
    return amount.toInt().toString();
  }

  return amount.toStringAsFixed(2);
}
