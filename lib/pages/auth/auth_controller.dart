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
    debugPrint('[FCM_DEBUG][AUTH] AuthController.onReady called');
    await getFireBaseToken();
    super.onReady();
  }

  Future<String?> getFireBaseToken() async {
    try {
      firebaseNotificationController ??=
          Get.find<FirebaseMessagingController>();
      debugPrint('[FCM_DEBUG][AUTH] Fetching FCM token via FirebaseMessagingController');
      await firebaseNotificationController!.getFCMTokenWithRetry().timeout(
        const Duration(seconds: 18),
      );
      final token = firebaseNotificationController!.fcm_token;
      fcmToken.value = token ?? "";
      isTokenLoaded.value = token != null && token.isNotEmpty;
      debugPrint(
        '[FCM_DEBUG][AUTH] getFireBaseToken result: loaded=${isTokenLoaded.value}; '
        'token=(${FirebaseMessagingController.describeToken(token)})',
      );
      return isTokenLoaded.value ? token : null;
    } catch (e, st) {
      fcmToken.value = "";
      isTokenLoaded.value = false;
      debugPrint('[FCM_DEBUG][AUTH] getFireBaseToken error: $e\n$st');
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
      debugPrint('[FCM_DEBUG][LOGIN] ========== LOGIN FLOW START ==========');
      debugPrint(
        '[FCM_DEBUG][LOGIN] Existing state before login: '
        'feCodeInput=${feCode.text.trim()}; '
        'prevBoxRegisteredToken=(${FirebaseMessagingController.describeToken(box.read('fcm_registered_token')?.toString())}); '
        'prevAuthPresent=${(box.read(apiKeys.apiToken) ?? '').toString().isNotEmpty}',
      );
      final token = await getFireBaseToken();
      if (token == null || token.isEmpty) {
        debugPrint('[FCM_DEBUG][LOGIN] ABORT: FCM token is null/empty');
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
          ..[apiKeys.deviceToken] = FirebaseMessagingController.describeToken(token);
        debugPrint('[FCM_DEBUG][LOGIN] Request body: $debugBody');
        debugPrint('[FCM_DEBUG][LOGIN] FULL_DEVICE_TOKEN_SENT=$token');
      }

      final response = await apiProvider
          .postRequest(apiEndPoints.login, model)
          .timeout(const Duration(seconds: 25));
      if (response is! Map<String, dynamic>) {
        debugPrint('[FCM_DEBUG][LOGIN] Invalid response type: ${response.runtimeType}');
        throw const FormatException("Invalid login response");
      }
      final result = BaseApiResponse.fromJson(response);
      debugPrint(
        '[FCM_DEBUG][LOGIN] Response status_code=${result.status_code}; message=${result.message}',
      );
      if (result.status_code == 200) {
        userData = UserData.fromJson(result.data);
        final returnedToken = userData.deviceToken;
        debugPrint(
          '[FCM_DEBUG][LOGIN] Parsed user: id=${userData.id}; code=${userData.code}; '
          'roleId=${userData.roleId}; active=${userData.active}; '
          'isSignedIn=${userData.isSignedIn}; '
          'apiTokenPresent=${(userData.apiToken ?? '').isNotEmpty}; '
          'returnedDeviceToken=(${FirebaseMessagingController.describeToken(returnedToken)}); '
          'sentMatchesReturned=${returnedToken == token}',
        );
        if (kDebugMode && returnedToken != null && returnedToken != token) {
          debugPrint(
            '[FCM_DEBUG][LOGIN] WARNING: TOKEN MISMATCH! '
            'sent=$token | returned=$returnedToken',
          );
        }
        if ((userData.roleId ?? 0) != 4) {
          debugPrint('[FCM_DEBUG][LOGIN] ABORT: roleId=${userData.roleId} != 4');
          utils.closeLoadingDialog();
          utils.errorDialog("Please Login using driver credentials");
          return false;
        }
        box.write(apiKeys.apiToken, userData.apiToken);
        box.write(apiKeys.feCode, userData.code);
        box.write('fcm_registered_token', token);
        await userRepository.deleteUser();
        await userRepository.saveUser(userData);
        firebaseNotificationController?.logStateSnapshot('after_login_success');
        debugPrint('[FCM_DEBUG][LOGIN] ========== LOGIN FLOW SUCCESS ==========');
        utils.closeLoadingDialog();
        return true;
      }
      debugPrint('[FCM_DEBUG][LOGIN] Login failed: status_code=${result.status_code}');
      utils.closeLoadingDialog();
      utils.errorDialog(_loginErrorMessage(result.message));
      return false;
    } catch (e, st) {
      debugPrint('[FCM_DEBUG][LOGIN] Login exception: $e\n$st');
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
