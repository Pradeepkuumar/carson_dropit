import 'package:carson_zyppy/firebase_notifications/firebase_notifiction_controller.dart';
import 'package:carson_zyppy/global/consts.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../../core/network/base_api_response.dart';
import '../../global/global.dart';
import '../../local_db/entity/UserData.dart';

class AuthController extends GetxController {
  var isLoading = true.obs;
  var showSplashScreen = true.obs;
  bool _loginInProgress = false;
  var userId = 0.obs;
  var userData = UserData();
  final TextEditingController feCode = TextEditingController();
  final TextEditingController password = TextEditingController();
  FirebaseMessagingController? firebaseNotificationController;
  var fcmToken = "".obs;
  var isTokenLoaded = false.obs;

  @override
  void onInit() {
    getUser();
    Future.delayed(const Duration(seconds: 3), () {
      showSplashScreen.value = false;
    });
    super.onInit();
  }

  @override
  void onReady() async {
    await getFireBaseToken();
    super.onReady();
  }

  Future<String?> getFireBaseToken() async {
    try {
      firebaseNotificationController ??=
          Get.find<FirebaseMessagingController>();
      await firebaseNotificationController!.getFCMTokenWithRetry().timeout(
        const Duration(seconds: 18),
      );
      final token = firebaseNotificationController!.fcm_token;
      fcmToken.value = token ?? "";
      isTokenLoaded.value = token != null && token.isNotEmpty;
      return isTokenLoaded.value ? token : null;
    } catch (e) {
      fcmToken.value = "";
      isTokenLoaded.value = false;
      return null;
    }
  }

  getUser(){
    try {
      userId.value = box.read(USER_ID_KEY);
    } catch (e) {
      // utils.errorSnackBar("Exception", e.toString());
    }
  }

  Future<bool> login() async {
    if (_loginInProgress) return false;
    _loginInProgress = true;
    utils.showLoadingDialog("Signing in...");
    try {
      final token = await getFireBaseToken();
      if (token == null || token.isEmpty) {
        utils.closeLoadingDialog();
        utils.errorSnackBar(
          "Notifications unavailable",
          "Could not get a device token. Check your connection and retry.",
        );
        return false;
      }
      final model = <String, dynamic>{
        apiKeys.feCode: feCode.text.trim(),
        apiKeys.password: password.text,
        apiKeys.deviceToken: token,
        apiKeys.appType: 'driver',
      };
      if (kDebugMode) {
        final debugBody = Map<String, dynamic>.from(model)
          ..[apiKeys.password] = '<redacted>'
          ..[apiKeys.deviceToken] = '<redacted>'
          ..[apiKeys.appType] = '<redacted>'
        ;
        debugPrint('Login request body: $debugBody');
      }

      final response = await apiProvider
          .postRequest(apiEndPoints.login, model)
          .timeout(const Duration(seconds: 25));
      if (response is! Map<String, dynamic>) {
        throw const FormatException("Invalid login response");
      }
      final result = BaseApiResponse.fromJson(response);
      if (result.status_code == 200) {
        userData = UserData.fromJson(result.data);
        if ((userData.roleId ?? 0) != 4) {
          utils.closeLoadingDialog();
          utils.errorDialog("Please Login using driver credentials");
          return false;
        }
        box.write(apiKeys.apiToken, userData.apiToken);
        box.write(apiKeys.feCode, userData.code);
        box.write('fcm_registered_token', token);
        await userRepository.deleteUser();
        await userRepository.saveUser(userData);
        utils.closeLoadingDialog();
        return true;
      }
      utils.closeLoadingDialog();
      utils.errorDialog(_loginErrorMessage(result.message));
      return false;
    } catch (e) {
      utils.closeLoadingDialog();
      utils.errorDialog(
        "Invalid FE Code or Password. Please check your credentials and try again.",
      );
      return false;
    } finally {
      _loginInProgress = false;
    }
  }

  String _loginErrorMessage(String? apiMessage) {
    final message = apiMessage?.trim();
    if (message == null || message.isEmpty) {
      return "Invalid FE Code or Password. Please check your credentials and try again.";
    }
    return "Invalid FE Code or Password. Please check your credentials and try again.";
  }

  @override
  void onClose() {}
}
