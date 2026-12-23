import '../core/network/base_api_response.dart';
import '../global/consts.dart';
import '../global/global.dart';
import '../local_db/entity/UserData.dart';
import 'order_request_model.dart';

class OrderRequestRepository {
  Future<UserData> _requireSignedInUser() async {
    final token = (box.read(apiKeys.apiToken) ?? '').toString();
    if (token.isEmpty) {
      throw StateError('Your session has expired. Please sign in again.');
    }

    final user = await userRepository.getUser();
    if (user == null || (user.code ?? '').isEmpty) {
      throw StateError('Your rider profile is unavailable. Please sign in again.');
    }
    return user;
  }

  Future<OrderRequestModel> fetchOrderDetails(
    OrderRequestModel request,
  ) async {
    final user = await _requireSignedInUser();
    final response = await apiProvider.getRequestWithQueryParams(
      '${apiEndPoints.driverOrderDetails}/${request.awbNo}',
      {apiKeys.feCode: user.code},
    );
    if (response is! Map<String, dynamic>) {
      throw const FormatException('The order details response was invalid.');
    }

    final result = BaseApiResponse.fromJson(response);
    if (result.status_code != 200) {
      throw StateError(_messageOrDefault(result.message));
    }

    final dynamic data = result.data;
    final dynamic orderJson =
        data is List ? (data.isEmpty ? null : data.first) : data;
    if (orderJson is! Map<String, dynamic>) {
      throw const FormatException('The server did not return order details.');
    }
    return request.withOrderDetails(orderJson);
  }

  Future<void> accept(OrderRequestModel request) =>
      _submit(request, acceptOrder);

  Future<void> reject(OrderRequestModel request) =>
      _submit(request, rejectOrder);

  Future<void> _submit(OrderRequestModel request, String status) async {
    final user = await _requireSignedInUser();
    final response = await apiProvider.postRequest(
      apiEndPoints.acceptRejectOrder,
      {
        apiKeys.status: status,
        apiKeys.feCode: user.code,
        apiKeys.awbNo: request.awbNo,
      },
    );
    if (response is! Map<String, dynamic>) {
      throw const FormatException('The order response was invalid.');
    }

    final result = BaseApiResponse.fromJson(response);
    if (result.status_code != 200) {
      throw StateError(_messageOrDefault(result.message));
    }
  }

  String _messageOrDefault(String? message) {
    final trimmed = message?.trim();
    return trimmed == null || trimmed.isEmpty
        ? 'The order request could not be completed. Please try again.'
        : trimmed;
  }
}
