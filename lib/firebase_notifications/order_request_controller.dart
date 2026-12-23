import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../global/consts.dart';
import 'order_request_model.dart';
import 'order_request_repository.dart';

class OrderRequestController extends GetxController {
  OrderRequestController({
    required this.request,
    required OrderRequestRepository repository,
  }) : _repository = repository;

  final OrderRequestModel request;
  final OrderRequestRepository _repository;

  final RxnString errorMessage = RxnString();
  final RxnString processingAction = RxnString();

  bool get isSubmitting => processingAction.value != null;

  Future<bool> accept() => _submit(
        acceptOrder,
        _repository.accept,
      );

  Future<bool> reject() => _submit(
        rejectOrder,
        _repository.reject,
      );

  Future<bool> _submit(
    String action,
    Future<void> Function(OrderRequestModel) submit,
  ) async {
    if (isSubmitting) return false;
    processingAction.value = action;
    errorMessage.value = null;
    try {
      await submit(request);
      return true;
    } catch (error, stackTrace) {
      debugPrint('Incoming order $action failed: $error\n$stackTrace');
      errorMessage.value = _displayError(error);
      return false;
    } finally {
      processingAction.value = null;
    }
  }

  String _displayError(Object error) {
    final message = error.toString();
    return message.startsWith('Bad state: ')
        ? message.substring('Bad state: '.length)
        : message;
  }
}
