import 'package:cloud_firestore/cloud_firestore.dart';

enum ServiceRequestStatus {
  pending,
  accepted,
  scheduled,
  inProgress,
  completionPending,
  completed,
  rejected,
  cancelled,
}

extension ServiceRequestStatusX on ServiceRequestStatus {
  String get value {
    switch (this) {
      case ServiceRequestStatus.pending:
        return 'pending';
      case ServiceRequestStatus.accepted:
        return 'accepted';
      case ServiceRequestStatus.scheduled:
        return 'scheduled';
      case ServiceRequestStatus.inProgress:
        return 'in_progress';
      case ServiceRequestStatus.completionPending:
        return 'completion_pending';
      case ServiceRequestStatus.completed:
        return 'completed';
      case ServiceRequestStatus.rejected:
        return 'rejected';
      case ServiceRequestStatus.cancelled:
        return 'cancelled';
    }
  }

  String get label {
    switch (this) {
      case ServiceRequestStatus.pending:
        return 'Pending';
      case ServiceRequestStatus.accepted:
        return 'Accepted';
      case ServiceRequestStatus.scheduled:
        return 'Scheduled';
      case ServiceRequestStatus.inProgress:
        return 'In Progress';
      case ServiceRequestStatus.completionPending:
        return 'Awaiting Confirmation';
      case ServiceRequestStatus.completed:
        return 'Completed';
      case ServiceRequestStatus.rejected:
        return 'Rejected';
      case ServiceRequestStatus.cancelled:
        return 'Cancelled';
    }
  }

  String get labelBn => switch (this) {
    ServiceRequestStatus.pending => 'অপেক্ষায়',
    ServiceRequestStatus.accepted => 'গৃহীত',
    ServiceRequestStatus.scheduled => 'সময় ঠিক হয়েছে',
    ServiceRequestStatus.inProgress => 'কাজ চলছে',
    ServiceRequestStatus.completionPending => 'নিশ্চিতকরণের অপেক্ষায়',
    ServiceRequestStatus.completed => 'সম্পন্ন',
    ServiceRequestStatus.rejected => 'প্রত্যাখ্যাত',
    ServiceRequestStatus.cancelled => 'বাতিল',
  };

  bool get isActive {
    return this == ServiceRequestStatus.pending ||
        this == ServiceRequestStatus.accepted ||
        this == ServiceRequestStatus.scheduled ||
        this == ServiceRequestStatus.inProgress ||
        this == ServiceRequestStatus.completionPending;
  }

  bool get isTerminal {
    return this == ServiceRequestStatus.completed ||
        this == ServiceRequestStatus.rejected ||
        this == ServiceRequestStatus.cancelled;
  }

  static ServiceRequestStatus fromValue(dynamic value) {
    switch ((value ?? '').toString().trim().toLowerCase()) {
      case 'accepted':
        return ServiceRequestStatus.accepted;
      case 'scheduled':
        return ServiceRequestStatus.scheduled;
      case 'in_progress':
      case 'inprogress':
      case 'in progress':
        return ServiceRequestStatus.inProgress;
      case 'completion_pending':
      case 'completionpending':
      case 'completion pending':
        return ServiceRequestStatus.completionPending;
      case 'completed':
        return ServiceRequestStatus.completed;
      case 'rejected':
        return ServiceRequestStatus.rejected;
      case 'cancelled':
      case 'canceled':
        return ServiceRequestStatus.cancelled;
      default:
        return ServiceRequestStatus.pending;
    }
  }
}

class ServiceRequestRecord {
  const ServiceRequestRecord({
    required this.id,
    required this.requesterId,
    required this.requesterName,
    required this.requesterPhotoUrl,
    required this.requesterPhone,
    required this.providerId,
    required this.providerName,
    required this.providerPhotoUrl,
    required this.providerPhone,
    required this.servicePostId,
    required this.serviceTitle,
    required this.serviceCategory,
    required this.serviceImage,
    required this.location,
    required this.details,
    required this.budget,
    required this.preferredDate,
    required this.status,
    required this.quoteAmount,
    required this.quoteNote,
    required this.quoteStatus,
    required this.commissionStatus,
    required this.reviewEligible,
    required this.scheduledAt,
    required this.scheduleNote,
    required this.conversationId,
    required this.paymentStatus,
    required this.paymentAmount,
    required this.reviewId,
    required this.reviewSubmitted,
    required this.cancellationReason,
    required this.cancelledBy,
    required this.createdAt,
    required this.updatedAt,
    required this.raw,
  });

  final String id;

  final String requesterId;
  final String requesterName;
  final String? requesterPhotoUrl;
  final String requesterPhone;

  final String providerId;
  final String providerName;
  final String? providerPhotoUrl;
  final String providerPhone;

  final String? servicePostId;
  final String serviceTitle;
  final String serviceCategory;
  final String? serviceImage;

  final String location;
  final String details;
  final String budget;
  final DateTime? preferredDate;

  final ServiceRequestStatus status;

  final double? quoteAmount;
  final String quoteNote;
  final String quoteStatus;
  final String commissionStatus;
  final bool reviewEligible;

  final DateTime? scheduledAt;
  final String scheduleNote;

  final String? conversationId;

  final String paymentStatus;
  final double? paymentAmount;

  final String? reviewId;
  final bool reviewSubmitted;

  final String cancellationReason;
  final String cancelledBy;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  final Map<String, dynamic> raw;

  bool isRequester(String? uid) {
    return uid != null && uid.isNotEmpty && uid == requesterId;
  }

  bool isProvider(String? uid) {
    return uid != null && uid.isNotEmpty && uid == providerId;
  }

  String counterpartName(String? uid) {
    if (isProvider(uid)) {
      return requesterName;
    }

    return providerName;
  }

  String counterpartId(String? uid) {
    if (isProvider(uid)) {
      return requesterId;
    }

    return providerId;
  }

  String counterpartPhone(String? uid) {
    if (isProvider(uid)) {
      return requesterPhone;
    }

    return providerPhone;
  }

  String? counterpartPhotoUrl(String? uid) {
    if (isProvider(uid)) {
      return requesterPhotoUrl;
    }

    return providerPhotoUrl;
  }

  bool get bookingConfirmed =>
      status == ServiceRequestStatus.scheduled ||
      status == ServiceRequestStatus.inProgress ||
      status == ServiceRequestStatus.completionPending ||
      status == ServiceRequestStatus.completed;

  factory ServiceRequestRecord.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return ServiceRequestRecord.fromMap(
      doc.id,
      doc.data() ?? const <String, dynamic>{},
    );
  }

  factory ServiceRequestRecord.fromMap(String id, Map<String, dynamic> data) {
    final quote = _map(data['quotation']);
    final schedule = _map(data['schedule']);
    final payment = _map(data['payment']);
    final review = _map(data['review']);
    final cancellation = _map(data['cancellation']);
    final financial = _map(data['financial']);

    return ServiceRequestRecord(
      id: id,
      requesterId: _text(data['requesterId']),
      requesterName: _text(data['requesterName'], fallback: 'Griyo User'),
      requesterPhotoUrl: _nullableText(data['requesterPhotoUrl']),
      requesterPhone: _text(data['requesterPhone']),
      providerId: _text(data['providerId']),
      providerName: _text(data['providerName'], fallback: 'Service Provider'),
      providerPhotoUrl: _nullableText(data['providerPhotoUrl']),
      providerPhone: _text(data['providerPhone']),
      servicePostId: _nullableText(data['servicePostId']),
      serviceTitle: _text(data['serviceTitle'], fallback: 'Service Request'),
      serviceCategory: _text(data['serviceCategory']),
      serviceImage: _nullableText(data['serviceImage']),
      location: _text(data['location']),
      details: _text(data['details']),
      budget: _text(data['budget']),
      preferredDate: _date(data['preferredDate']),
      status: ServiceRequestStatusX.fromValue(data['status']),
      quoteAmount: _number(quote['amount']),
      quoteNote: _text(quote['note']),
      quoteStatus: _text(
        quote['status'],
        fallback: quote['amount'] == null ? 'not_sent' : 'sent',
      ),
      commissionStatus: _text(financial['commissionStatus'], fallback: 'none'),
      reviewEligible: data['reviewEligible'] == true,
      scheduledAt: _date(schedule['scheduledAt']),
      scheduleNote: _text(schedule['note']),
      conversationId: _nullableText(data['conversationId']),
      paymentStatus: _text(payment['status'], fallback: 'unpaid'),
      paymentAmount: _number(payment['amount']),
      reviewId: _nullableText(review['reviewId'] ?? data['reviewId']),
      reviewSubmitted:
          review['submitted'] == true || data['reviewSubmitted'] == true,
      cancellationReason: _text(cancellation['reason']),
      cancelledBy: _text(cancellation['by']),
      createdAt: _date(data['createdAt']),
      updatedAt: _date(data['updatedAt']),
      raw: data,
    );
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return const <String, dynamic>{};
  }

  static String _text(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';

    return text.isEmpty ? fallback : text;
  }

  static String? _nullableText(dynamic value) {
    final text = _text(value);

    return text.isEmpty ? null : text;
  }

  static double? _number(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    final text = value?.toString().replaceAll(',', '').trim() ?? '';

    if (text.isEmpty) {
      return null;
    }

    final cleaned = text.replaceAll(RegExp(r'[^0-9.]'), '');

    return double.tryParse(cleaned);
  }

  static DateTime? _date(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }
}
