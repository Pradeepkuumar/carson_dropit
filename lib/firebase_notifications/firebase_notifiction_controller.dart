import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'dart:io';
<<<<<<< HEAD

import 'incoming_order_manager.dart';
=======
<<<<<<< HEAD
=======
import 'incoming_order_manager.dart';
>>>>>>> 97cb776 ("notification popup module")
>>>>>>> origin/ravi_coderootz
import 'notification_debug_logger.dart';
import '../global/global.dart';
import '../pages/dashboard/controller/rider_dashboard_controller.dart';

class FirebaseMessagingController extends GetxController {
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  String? fcm_token;
  bool isInitialized = false;
  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;
  StreamSubscription<RemoteMessage>? _openedMessageSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  var onNewNotification = false.obs;
  var notificationRevision = 0.obs;
  var onNewAssignedOrder = 0.obs;
  var onOrderCancelled = Rxn<Map<String, dynamic>>();

  static String describeToken(String? token) {
    if (token == null) return 'null';
    if (token.isEmpty) return 'empty';
    final prefix = token.length > 12 ? token.substring(0, 12) : token;
    final suffix = token.length > 8 ? token.substring(token.length - 8) : token;
    return 'len=${token.length}, hash=${token.hashCode}, preview=$prefix...$suffix';
  }

  void logStateSnapshot(String stage) {
    final storedFcm = box.read(apiKeys.fcmToken)?.toString();
    final registeredFcm = box.read('fcm_registered_token')?.toString();
    final authToken = (box.read(apiKeys.apiToken) ?? '').toString();
    final feCode = (box.read(apiKeys.feCode) ?? '').toString();
    debugPrint(
      '[FCM_DEBUG][SNAPSHOT][$stage] '
      'initialized=$isInitialized | '
      'fgListener=${_foregroundMessageSubscription != null} | '
      'openedListener=${_openedMessageSubscription != null} | '
      'refreshListener=${_tokenRefreshSubscription != null} | '
      'authPresent=${authToken.isNotEmpty} | '
      'feCode=$feCode | '
      'memToken=(${describeToken(fcm_token)}) | '
      'boxFcmToken=(${describeToken(storedFcm)}) | '
      'boxRegisteredToken=(${describeToken(registeredFcm)}) | '
      'memMatchesRegistered=${fcm_token != null && fcm_token == registeredFcm} | '
      'notifRevision=${notificationRevision.value} | '
      'onNewNotif=${onNewNotification.value} | '
      'onNewAssigned=${onNewAssignedOrder.value}',
    );
    if (kDebugMode && fcm_token != null && fcm_token!.isNotEmpty) {
      debugPrint('[FCM_DEBUG][SNAPSHOT][$stage] FULL_FCM_TOKEN=$fcm_token');
    }
  }

  @override
  void onInit() {
    super.onInit();
    debugPrint(
      '[FCM_DEBUG][CONTROLLER] onInit called; isInitialized=$isInitialized; instance=${identityHashCode(this)}',
    );
    if (!isInitialized) {
      isInitialized = true;
      fcm_token = box.read(apiKeys.fcmToken);
      debugPrint('[FCM_LIFECYCLE] Controller initialized once');
      logStateSnapshot('controller_onInit_start');
      _registerTapHandlers();
      _registerForegroundMessageListener();
      listenForTokenRefresh();
      _initializeFirebaseMessaging();
      initializeLocalNotifications();
    }
  }

  void _registerTapHandlers() {
    // Background -> tapped (app was alive, not on screen).
    _openedMessageSubscription ??= FirebaseMessaging.onMessageOpenedApp.listen((
      RemoteMessage message,
    ) {
      debugPrint(
        '[FCM_LIFECYCLE] Notification opened from background: id=${message.messageId}; type=${message.data['type']}',
      );
      _markNotificationEvent(source: 'opened-from-background');
      print('App opened from notification: ${message.messageId}');
      // Fires the instant Android resumes the activity, sometimes before
      // Flutter's engine has reattached its surface - navigating right away
      // can render into a frame that isn't on screen yet, showing as a
      // blank/white screen. Deferring to the next frame avoids that.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateFromNotificationData(message.data);
      });
      // Make sure that next frame actually comes, so the callback isn't
      // left waiting on an idle engine.
      WidgetsBinding.instance.scheduleFrame();
    });

    // Killed -> launched by tapping an FCM (system tray) notification.
    FirebaseMessaging.instance.getInitialMessage().then((
      RemoteMessage? message,
    ) {
      debugPrint(
        '[FCM_DEBUG][TAP] getInitialMessage completed: hasMessage=${message != null}; id=${message?.messageId}',
      );
      if (message != null) {
        debugPrint(
          '[FCM_LIFECYCLE] Initial notification opened: id=${message.messageId}; type=${message.data['type']}',
        );
        _markNotificationEvent(source: 'initial-message');
        _navigateFromNotificationData(message.data);
      }
    }).catchError((Object e, StackTrace st) {
      debugPrint('[FCM_DEBUG][TAP] getInitialMessage error: $e\n$st');
    });
  }

  void _registerForegroundMessageListener() {
    if (_foregroundMessageSubscription != null) return;
    _foregroundMessageSubscription = FirebaseMessaging.onMessage.listen(
      (RemoteMessage message) {
        _handleIncomingMessage(message, source: 'foreground');
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[FCM_LIFECYCLE] Foreground listener error: $error');
      },
    );
    debugPrint('[FCM_LIFECYCLE] Foreground listener registered');
  }

  void _handleIncomingMessage(RemoteMessage message, {required String source}) {
    final data = message.data;
    final title =
        message.notification?.title ?? data['title'] ?? 'Notification';
    final body = message.notification?.body ?? data['body'] ?? '';
    final type = data['type'] ??
        data['notification_type'] ??
        data['notificationType'] ??
        '';
    NotificationDebugLogger.logReceived(message, source: source);
<<<<<<< HEAD
    debugPrint(
      '[INCOMING_POPUP][FCM] _handleIncomingMessage: source=$source; '
      'type=$type; messageId=${message.messageId}; dataKeys=${data.keys.toList()}',
    );
=======
<<<<<<< HEAD
=======
    unawaited(IncomingOrderManager.instance.handleMessage(message));
>>>>>>> 97cb776 ("notification popup module")
>>>>>>> origin/ravi_coderootz

    // Trigger Accept/Reject incoming order popup for foreground pushes.
    if (source == 'foreground') {
      debugPrint('[INCOMING_POPUP][FCM] Forwarding foreground message to IncomingOrderManager');
      unawaited(IncomingOrderManager.instance.handleMessage(message));
    }

    _markNotificationEvent(source: source, type: type.toString());
    // A cancellation isn't a new assigned order - only refresh.
    if (type != 'NearByOrders' && type != 'OrderCancelled') {
      onNewAssignedOrder.value++;
    }
    if (type == 'OrderCancelled') {
      onOrderCancelled.value = Map<String, dynamic>.from(data);
    }

    final String sound;
    final String channelId;
    switch (type) {
      case 'NearByOrders':
        sound = data['sound'] ?? 'nearby_order';
        channelId = 'nearby_orders_channel';
        break;
      case 'OrderCancelled':
        sound = data['sound'] ?? 'order_cancelled';
        channelId = 'order_cancellation_channel';
        break;
      default:
        sound = data['sound'] ?? 'new_order';
        channelId = 'assigned_new_order_channel';
    }

    _showNotification(
      title: title,
      body: body,
      soundName: sound,
      channelId: channelId,
      payload: jsonEncode(data),
    );
  }

  void _markNotificationEvent({required String source, String? type}) {
    notificationRevision.value++;
    onNewNotification.value = true;
    debugPrint(
      '[FCM_LIFECYCLE] Notification event raised: source=$source; type=${type ?? 'unknown'}; revision=${notificationRevision.value}',
    );
  }

  Future<void> _initializeFirebaseMessaging() async {
    debugPrint('[FCM_DEBUG][INIT] _initializeFirebaseMessaging started');
    try {
      final beforeSettings = await _firebaseMessaging.getNotificationSettings();
      debugPrint(
        '[FCM_DEBUG][INIT] Notification settings BEFORE requestPermission: '
        'auth=${beforeSettings.authorizationStatus}, alert=${beforeSettings.alert}, '
        'sound=${beforeSettings.sound}, badge=${beforeSettings.badge}',
      );

      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
        criticalAlert: true,
      );
      debugPrint(
        '[FCM_LIFECYCLE] Permission result: authorizationStatus=${settings.authorizationStatus}; '
        'alert=${settings.alert}; sound=${settings.sound}; badge=${settings.badge}',
      );

      // Foreground messages are shown by _showNotification (custom sounds) -
      // letting iOS also present the FCM banner showed every message twice.
      await _firebaseMessaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      debugPrint(
        '[FCM_DEBUG][INIT] setForegroundNotificationPresentationOptions done (alert=false, badge=true, sound=false)',
      );

      final autoInit = _firebaseMessaging.isAutoInitEnabled;
      debugPrint('[FCM_DEBUG][INIT] isAutoInitEnabled=$autoInit');

      await getFCMTokenWithRetry();
      logStateSnapshot('after_initializeFirebaseMessaging');
    } catch (e, st) {
      debugPrint('[FCM_DEBUG][INIT] Error initializing Firebase Messaging: $e\n$st');
    }
  }

  Future<void> getFCMTokenWithRetry() async {
    debugPrint(
      '[FCM_DEBUG][TOKEN] getFCMTokenWithRetry started; platform=${Platform.operatingSystem}; '
      'currentMemToken=(${describeToken(fcm_token)})',
    );
    // Keep startup/login responsive when Firebase or APNS is unavailable.
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        debugPrint('[FCM_DEBUG][TOKEN] Attempt ${attempt + 1}/3');
        if (Platform.isIOS) {
          final apnsToken = await _firebaseMessaging.getAPNSToken().timeout(
            const Duration(seconds: 5),
          );
          debugPrint(
            '[FCM_DEBUG][TOKEN] APNS token (attempt ${attempt + 1}): ${describeToken(apnsToken)}',
          );
          if (apnsToken == null) {
            await Future.delayed(const Duration(seconds: 1));
            continue;
          }
        }

        final token = await _firebaseMessaging.getToken().timeout(
          const Duration(seconds: 5),
        );
        debugPrint(
          '[FCM_DEBUG][TOKEN] getToken result (attempt ${attempt + 1}): ${describeToken(token)}',
        );
        if (token != null && token.isNotEmpty) {
          final previousMem = fcm_token;
          final registered = box.read('fcm_registered_token')?.toString();
          fcm_token = token;
          box.write(apiKeys.fcmToken, token);
          debugPrint(
            '[FCM_LIFECYCLE] Token retrieved: fingerprint=${token.hashCode}; '
            'changedFromMem=${previousMem != token}; '
            'local login token marker matches=${registered == token}; '
            'token=(${describeToken(token)})',
          );
          if (kDebugMode) {
            debugPrint('[FCM_DEBUG][TOKEN] FULL_FCM_TOKEN=$token');
          }
          return;
        }
      } catch (e, st) {
        debugPrint(
          '[FCM_DEBUG][TOKEN] Error getting FCM token (attempt ${attempt + 1}): $e\n$st',
        );
      }

      if (attempt < 2) {
        await Future.delayed(const Duration(seconds: 1));
      }
    }

    debugPrint(
      '[FCM_DEBUG][TOKEN] All 3 attempts failed; clearing fcm_token to null (was: ${describeToken(fcm_token)})',
    );
    fcm_token = null;
  }

  void initializeLocalNotifications() async {
    try {
      final initializationSettingsAndroid = AndroidInitializationSettings(
        'ic_notification',
      );

      final initializationSettingsIOS = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      final initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsIOS,
      );

      await _notificationsPlugin.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint('[FCM_DEBUG][LOCAL_NOTIF] Notification tapped: ${response.payload}');
          _handleNotificationTap(response);
        },
      );
      debugPrint('[FCM_DEBUG][LOCAL_NOTIF] Local notifications initialized');
      // Create multiple notification channels with different sounds
      await _createNotificationChannels();

      // Killed -> launched by tapping one of our own local notifications
      // (shown while in foreground, app killed afterwards) -
      // onDidReceiveNotificationResponse doesn't fire for that case.
      final launchDetails = await _notificationsPlugin
          .getNotificationAppLaunchDetails();
      debugPrint(
        '[FCM_DEBUG][LOCAL_NOTIF] Launch details: didLaunch=${launchDetails?.didNotificationLaunchApp}',
      );
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final response = launchDetails!.notificationResponse;
        if (response != null) _handleNotificationTap(response);
      }
    } catch (e, st) {
      debugPrint('[FCM_DEBUG][LOCAL_NOTIF] Error initializing local notifications: $e\n$st');
    }
  }

  Future<void> _createNotificationChannels() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
          _notificationsPlugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();

      if (androidImplementation != null) {
        // Channel for nearby orders with custom sound
        const AndroidNotificationChannel nearbyOrdersChannel =
            AndroidNotificationChannel(
              'nearby_orders_channel',
              'Nearby Orders',
              description: 'Notifications for nearby orders',
              importance: Importance.high,
              playSound: true,
              sound: RawResourceAndroidNotificationSound('nearby_order'),
              enableVibration: true,
            );

        // Channel for assigned/new orders with custom sound
        const AndroidNotificationChannel newOrdersChannel =
            AndroidNotificationChannel(
              'assigned_new_order_channel',
              'New Orders',
              description: 'Notifications for new assigned orders',
              importance: Importance.high,
              playSound: true,
              sound: RawResourceAndroidNotificationSound('new_order'),
              enableVibration: true,
            );

        // Channel for cancelled orders ("Order cancelled! Please check your
        // order list.") - max importance, the rider must stop the delivery.
        const AndroidNotificationChannel orderCancelledChannel =
            AndroidNotificationChannel(
              'order_cancellation_channel',
              'Order Cancelled',
              description: 'Notifications for cancelled orders',
              importance: Importance.max,
              playSound: true,
              sound: RawResourceAndroidNotificationSound('order_cancelled'),
              enableVibration: true,
            );

        // Default channel
        const AndroidNotificationChannel defaultChannel =
            AndroidNotificationChannel(
              'default_channel',
              'Default Notifications',
              description: 'Channel for all other notifications',
              importance: Importance.high,
              playSound: true,
              enableVibration: true,
            );

        // Create all channels
        await androidImplementation.createNotificationChannel(
          nearbyOrdersChannel,
        );
        await androidImplementation.createNotificationChannel(newOrdersChannel);
        await androidImplementation.createNotificationChannel(
          orderCancelledChannel,
        );
        // Replaced by order_cancellation_channel (the id the backend sends).
        await androidImplementation.deleteNotificationChannel(
          channelId: 'order_cancelled_channel',
        );
        await androidImplementation.createNotificationChannel(defaultChannel);

        final areNotificationsEnabled =
            await androidImplementation.areNotificationsEnabled();
        debugPrint(
          '[FCM_DEBUG][LOCAL_NOTIF] Notification channels created; android areNotificationsEnabled=$areNotificationsEnabled',
        );
      }
    } catch (e, st) {
      debugPrint('[FCM_DEBUG][LOCAL_NOTIF] Error creating notification channels: $e\n$st');
    }
  }

  Future<void> _showNotification({
    required String title,
    required String body,
    String? soundName,
    String? channelId,
    String? payload,
  }) async {
    try {
      // Use provided channelId or default
      final String notificationChannelId = channelId ?? 'default_channel';
      final String channelName = _getChannelName(notificationChannelId);

      // Android notification details with custom sound
      final AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
            notificationChannelId,
            channelName,
            channelDescription: 'Channel for $channelName',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            sound: soundName != null
                ? RawResourceAndroidNotificationSound(soundName)
                : null, // null will use default channel sound
            enableVibration: true,
            styleInformation: BigTextStyleInformation(body),
          );

      // iOS notification details with custom sound
      final DarwinNotificationDetails iOSPlatformChannelSpecifics =
          DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            sound: soundName != null
                ? '$soundName.aiff'
                : 'default', // iOS needs extension
            interruptionLevel: InterruptionLevel.timeSensitive,
          );

      final NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iOSPlatformChannelSpecifics,
      );

      await _notificationsPlugin.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title: title,
        body: body,
        notificationDetails: platformChannelSpecifics,
        payload: payload,
      );

      debugPrint(
        '[FCM_DEBUG][LOCAL_NOTIF] Notification shown: title="$title", sound=$soundName, channel=$notificationChannelId',
      );
    } catch (e, st) {
      debugPrint('[FCM_DEBUG][LOCAL_NOTIF] Error showing notification: $e\n$st');
    }
  }

  String _getChannelName(String channelId) {
    switch (channelId) {
      case 'nearby_orders_channel':
        return 'Nearby Orders';
      case 'assigned_new_order_channel':
        return 'New Orders';
      case 'order_cancellation_channel':
        return 'Order Cancelled';
      default:
        return 'Default Notifications';
    }
  }

  void _handleNotificationTap(NotificationResponse response) {
    print('Notification tapped with payload: ${response.payload}');
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      _navigateFromNotificationData(data);
    } catch (e) {
      print('Error decoding notification payload: $e');
    }
  }

  String? _lastTappedRef;
  DateTime? _lastTappedAt;

  // Shared by all four tap paths (foreground local-notification tap,
  // background onMessageOpenedApp, killed getInitialMessage, killed
  // local-notification launch) so tapping any notification type opens its
  // order detail regardless of app state or platform.
  void _navigateFromNotificationData(Map<String, dynamic> data) {
    final orderRef = (data['awb_number'] ?? '').toString();
    if (orderRef.isEmpty) return;

    // Two paths can report the same tap (e.g. getInitialMessage and the
    // local-notification launch details) - open it only once.
    final now = DateTime.now();
    if (_lastTappedRef == orderRef &&
        _lastTappedAt != null &&
        now.difference(_lastTappedAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastTappedRef = orderRef;
    _lastTappedAt = now;

    // Always stash first; RiderDashboardController opens it once its
    // initial load is done (consumePendingNotificationOrder is a no-op
    // before that). On a cold start the splash screen's Get.offAllNamed
    // would otherwise wipe out a detail screen opened too early.
    RiderDashboardController.pendingFocusOrderRef = orderRef;
    if (Get.isRegistered<RiderDashboardController>()) {
      Get.find<RiderDashboardController>().consumePendingNotificationOrder();
    }
  }

  Future<void> refreshFCMToken() async {
    await getFCMTokenWithRetry();
  }

  void listenForTokenRefresh() {
    if (_tokenRefreshSubscription != null) return;
    _tokenRefreshSubscription = _firebaseMessaging.onTokenRefresh.listen(
      (String newToken) {
        final previousToken = fcm_token;
        fcm_token = newToken;
        box.write(apiKeys.fcmToken, newToken);
        final registeredToken = box.read('fcm_registered_token');
        final registrationRequired = registeredToken != newToken;
        if (registrationRequired) {
          box.remove('fcm_registered_token');
        }
        debugPrint(
          '[FCM_LIFECYCLE] Token refreshed: '
          'prev=(${describeToken(previousToken)}); '
          'new=(${describeToken(newToken)}); '
          'authenticated=${(box.read(apiKeys.apiToken) ?? '').toString().isNotEmpty}; '
          'backend registration required=$registrationRequired',
        );
        if (kDebugMode) {
          debugPrint('[FCM_DEBUG][TOKEN_REFRESH] FULL_NEW_FCM_TOKEN=$newToken');
        }
        // This client currently has no authenticated token-update endpoint.
        // Do not call login again or persist the driver's password here.
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[FCM_LIFECYCLE] Token refresh listener error: $error\n$stackTrace');
      },
    );
    debugPrint('[FCM_LIFECYCLE] Token refresh listener registered');
  }
}
