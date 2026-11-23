import 'package:cloud_firestore/cloud_firestore.dart';

enum ServiceNeedOfferStatus { active, selected, notSelected, withdrawn, closed }

extension ServiceNeedOfferStatusX on ServiceNeedOfferStatus {
  String get value {
    switch (this) {
      case ServiceNeedOfferStatus.active:
        return 'active';
      case ServiceNeedOfferStatus.selected:
        return 'selected';
      case ServiceNeedOfferStatus.notSelected:
        return 'not_selected';
      case ServiceNeedOfferStatus.withdrawn:
        return 'withdrawn';
      case ServiceNeedOfferStatus.closed:
        return 'closed';
    }
  }

  String get label {
    switch (this) {
      case ServiceNeedOfferStatus.active:
        return 'Active';
      case ServiceNeedOfferStatus.selected:
        return 'Selected';
      case ServiceNeedOfferStatus.notSelected:
        return 'Not Selected';
      case ServiceNeedOfferStatus.withdrawn:
        return 'Withdrawn';
      case ServiceNeedOfferStatus.closed:
        return 'Closed';
    }
  }

  static ServiceNeedOfferStatus fromValue(dynamic value) {
    switch (value?.toString().trim().toLowerCase()) {
      case 'selected':
        return ServiceNeedOfferStatus.selected;
      case 'not_selected':
      case 'not selected':
      case 'rejected':
        return ServiceNeedOfferStatus.notSelected;
      case 'withdrawn':
        return ServiceNeedOfferStatus.withdrawn;
      case 'closed':
        return ServiceNeedOfferStatus.closed;
      default:
        return ServiceNeedOfferStatus.active;
    }
  }
}

class ServiceNeedOffer {
  const ServiceNeedOffer({
    required this.id,
    required this.serviceNeedId,
    required this.customerId,
    required this.providerId,
    required this.providerName,
    required this.providerPhotoUrl,
    required this.categoryId,
    required this.categoryTitle,
    required this.jobTitle,
    required this.area,
    required this.amount,
    required this.message,
    required this.estimatedDuration,
    required this.availableDate,
    required this.availableTime,
    required this.status,
    required this.serviceRequestId,
    required this.createdAt,
    required this.updatedAt,
    required this.raw,
  });

  final String id;
  final String serviceNeedId;
  final String customerId;

  final String providerId;
  final String providerName;
  final String? providerPhotoUrl;

  final String categoryId;
  final String categoryTitle;
  final String jobTitle;
  final String area;

  final double amount;
  final String message;
  final String estimatedDuration;

  final DateTime? availableDate;
  final String availableTime;

  final ServiceNeedOfferStatus status;
  final String? serviceRequestId;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  final Map<String, dynamic> raw;

  bool get isActive => status == ServiceNeedOfferStatus.active;

  bool get isSelected => status == ServiceNeedOfferStatus.selected;

  bool get canProviderEdit => isActive;

  bool get canProviderWithdraw => isActive;

  bool get isTerminal => !isActive;

  String get amountLabel => '৳${_formatMoney(amount)}';

  String get availabilityLabel {
    final parts = <String>[];
    final date = availableDate;

    if (date != null) {
      parts.add('${date.day}/${date.month}/${date.year}');
    }

    final time = availableTime.trim();

    if (time.isNotEmpty) {
      parts.add(time);
    }

    return parts.isEmpty ? 'Flexible' : parts.join(' • ');
  }

  factory ServiceNeedOffer.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return ServiceNeedOffer.fromMap(
      doc.id,
      doc.data() ?? const <String, dynamic>{},
    );
  }

  factory ServiceNeedOffer.fromMap(String id, Map<String, dynamic> data) {
    final job = _map(data['job']);
    final availability = _map(data['availability']);

    return ServiceNeedOffer(
      id: id,
      serviceNeedId: _text(data['serviceNeedId'] ?? data['serviceNeedPostId']),
      customerId: _text(data['customerId']),
      providerId: _text(data['providerId']),
      providerName: _text(data['providerName'], fallback: 'Griyo Provider'),
      providerPhotoUrl: _nullableText(data['providerPhotoUrl']),
      categoryId: _text(job['categoryId'] ?? data['categoryId']),
      categoryTitle: _text(
        job['categoryTitle'] ?? data['categoryTitle'],
        fallback: 'Home Service',
      ),
      jobTitle: _text(
        job['title'] ?? data['jobTitle'],
        fallback: 'Service Needed',
      ),
      area: _text(job['area'] ?? data['area']),
      amount: _number(data['amount']),
      message: _text(data['message'] ?? data['note']),
      estimatedDuration: _text(data['estimatedDuration']),
      availableDate: _date(availability['date'] ?? data['availableDate']),
      availableTime: _text(
        availability['time'] ?? data['availableTime'],
        fallback: 'Flexible',
      ),
      status: ServiceNeedOfferStatusX.fromValue(data['status']),
      serviceRequestId: _nullableText(data['serviceRequestId']),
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

double _number(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }

  return double.tryParse(value?.toString().replaceAll(',', '').trim() ?? '') ??
      0;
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

String _formatMoney(double value) {
  final fixed = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  final parts = fixed.split('.');
  final digits = parts.first;
  final buffer = StringBuffer();

  for (var index = 0; index < digits.length; index++) {
    final positionFromEnd = digits.length - index;

    buffer.write(digits[index]);

    if (positionFromEnd > 1 && positionFromEnd % 3 == 1) {
      buffer.write(',');
    }
  }

  if (parts.length == 2) {
    buffer
      ..write('.')
      ..write(parts[1]);
  }

  return buffer.toString();
}
