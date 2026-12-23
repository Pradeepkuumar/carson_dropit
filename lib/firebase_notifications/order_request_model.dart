class OrderRequestModel {
  const OrderRequestModel({
    required this.awbNo,
    this.title,
    this.pickupLocation,
    this.deliveryLocation,
    this.distance,
    this.merchantName,
    this.itemName,
    this.quantity,
    this.paymentType,
    this.orderAmount,
    this.detailsUnavailable = false,
    this.payload = const {},
  });

  final String awbNo;
  final String? title;
  final String? pickupLocation;
  final String? deliveryLocation;
  final String? distance;
  final String? merchantName;
  final String? itemName;
  final String? quantity;
  final String? paymentType;
  final String? orderAmount;
  final bool detailsUnavailable;
  final Map<String, dynamic> payload;

  factory OrderRequestModel.fromNotificationData(
    Map<String, dynamic> data, {
    String? notificationTitle,
  }
  ) {
    final awbNo = _firstValue(data, const ['awb_number', 'awb_no']);
    if (awbNo == null) {
      throw const FormatException('Notification is missing the order number.');
    }

    return OrderRequestModel(
      awbNo: awbNo,
      title: _resolveTitle(data, notificationTitle: notificationTitle),
      pickupLocation: _firstValue(data, const [
        'pickup_location_name',
        'pickup_address',
      ]),
      deliveryLocation: _firstValue(data, const ['consignee_address']),
      distance: _firstValue(data, const ['distance_in_kms', 'distance']),
      merchantName: _firstValue(data, const ['merchant_name']),
      itemName: _firstValue(data, const ['item_name']),
      quantity: _firstValue(data, const ['quantity']),
      paymentType: _firstValue(data, const ['payment_type']),
      orderAmount: _firstValue(data, const ['order_amount', 'item_amount']),
      payload: Map<String, dynamic>.unmodifiable(data),
    );
  }

  OrderRequestModel withOrderDetails(Map<String, dynamic> details) {
    return OrderRequestModel(
      awbNo: _firstValue(details, const ['awb_no', 'awb_number']) ?? awbNo,
      title: title ?? _resolveTitle(details),
      pickupLocation: _firstValue(details, const [
            'pickup_location_name',
            'pickup_address',
          ]) ??
          pickupLocation,
      deliveryLocation:
          _firstValue(details, const ['consignee_address']) ?? deliveryLocation,
      distance:
          _firstValue(details, const ['distance_in_kms', 'distance']) ??
              distance,
      merchantName: _firstValue(details, const ['merchant_name']) ?? merchantName,
      itemName: _firstValue(details, const ['item_name']) ?? itemName,
      quantity: _firstValue(details, const ['quantity']) ?? quantity,
      paymentType: _firstValue(details, const ['payment_type']) ?? paymentType,
      orderAmount: _firstValue(details, const [
            'order_amount',
            'item_amount',
          ]) ??
          orderAmount,
      detailsUnavailable: false,
      payload: Map<String, dynamic>.unmodifiable({...payload, ...details}),
    );
  }

  OrderRequestModel withUnavailableDetails() {
    return OrderRequestModel(
      awbNo: awbNo,
      title: title,
      pickupLocation: pickupLocation,
      deliveryLocation: deliveryLocation,
      distance: distance,
      merchantName: merchantName,
      itemName: itemName,
      quantity: quantity,
      paymentType: paymentType,
      orderAmount: orderAmount,
      detailsUnavailable: true,
      payload: payload,
    );
  }

  static String? _firstValue(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static String? _resolveTitle(
    Map<String, dynamic> data, {
    String? notificationTitle,
  }) {
    final title = notificationTitle?.trim();
    if (title != null && title.isNotEmpty) return title;

    final payloadTitle = _firstValue(data, const [
      'title',
      'notification_title',
      'notificationTitle',
    ]);
    if (payloadTitle != null) return payloadTitle;

    final orderType = _firstValue(data, const [
      'order_type',
      'orderType',
      'service_type',
      'serviceType',
      'job_type',
      'type',
    ]);
    if (orderType == null) return null;

    final normalized = orderType.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    final compact = normalized.toLowerCase().replaceAll(' ', '');
    if (normalized.isEmpty ||
        compact == 'nearbyorders' ||
        compact == 'ordercancelled') {
      return null;
    }

    final formatted = normalized
        .split(RegExp(r'\s+'))
        .map((word) {
          if (RegExp(r'\d').hasMatch(word)) return word.toUpperCase();
          return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
        })
        .join(' ');
    if (formatted.toLowerCase() == 'order' ||
        formatted.toLowerCase().endsWith(' order')) {
      return formatted;
    }
    return '$formatted Order';
  }
}
