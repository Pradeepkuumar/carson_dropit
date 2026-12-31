import 'dart:convert';
import 'dart:ui';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:carson_zyppy/app_pages/app_pages.dart';
import 'package:carson_zyppy/core/theme/AppTheme.dart';
import 'package:carson_zyppy/core/theme/app_colors.dart';
import 'package:carson_zyppy/firebase_notifications/firebase_notifiction_controller.dart';
import 'package:carson_zyppy/firebase_notifications/notification_debug_logger.dart';
import 'package:carson_zyppy/firebase_options.dart';
import 'package:carson_zyppy/local_db/dataBase/database.dart';
import 'package:carson_zyppy/local_db/user_repo.dart';
import 'package:carson_zyppy/local_db/userRepository/db/floor_database.dart';
import 'package:carson_zyppy/splash_screen/splash_screen.dart';
import 'package:upgrader/upgrader.dart';
import 'package:carson_zyppy/global/consts.dart';
import 'package:carson_zyppy/global/global.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  NotificationDebugLogger.logReceived(message, source: 'background');
  final data = message.data;

  // Notification payloads are displayed by Android/iOS. Data-only pushes need
  // a local notification while the app is backgrounded or terminated.
  if (message.notification != null) {
    debugPrint('[FCM_LIFECYCLE] Background notification payload handled by OS');
    return;
  }

  final content = backgroundNotificationFor(data);
  if (content == null) {
    debugPrint(
      '[FCM_LIFECYCLE] Data-only push not shown (no title or order number): '
      'type=${data['type']}; keys=${data.keys.toList()}',
    );
    return;
  }

  final notifications = FlutterLocalNotificationsPlugin();
  final channel = AndroidNotificationChannel(
    content.channelId,
    content.channelName,
    description: content.channelDescription,
    importance: content.importance,
    sound: RawResourceAndroidNotificationSound(content.sound),
  );
  final android = notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(channel);
  await notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: DarwinInitializationSettings(),
    ),
  );
  await notifications.show(
    id: content.id,
    title: content.title,
    body: content.body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        content.channelId,
        content.channelName,
        channelDescription: content.channelDescription,
        importance: content.importance,
        priority: Priority.max,
        sound: RawResourceAndroidNotificationSound(content.sound),
        color: AppColors.primaryThemeColor,
        styleInformation: BigTextStyleInformation(content.body),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: '${content.sound}.aiff',
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    ),
    payload: jsonEncode(content.payload),
  );
  debugPrint(
    '[FCM_LIFECYCLE] Data-only background notification displayed: '
    'type=${data['type']}; channel=${content.channelId}',
  );
}

typedef BackgroundNotification = ({
  int id,
  String title,
  String body,
  String channelId,
  String channelName,
  String channelDescription,
  Importance importance,
  String sound,
  Map<String, dynamic> payload,
});

// What to show for a data-only push. The title/body sent by Firebase always
// win; missing ones are filled from the push type and order details. Null when
// the push has neither a title nor an order number (e.g. a silent refresh).
// Channels and sounds match FirebaseMessagingController.
@visibleForTesting
BackgroundNotification? backgroundNotificationFor(Map<String, dynamic> data) {
  String read(List<String> keys) {
    for (final key in keys) {
      final value = (data[key] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  final sentTitle = read(const ['title', 'notification_title']);
  final sentBody = read(const ['body']);
  final orderRef = read(const ['awb_number', 'awb_no']);
  if (sentTitle.isEmpty && sentBody.isEmpty && orderRef.isEmpty) return null;

  final merchant = read(const ['merchant_name']);
  final distance = read(const ['distance_in_kms', 'distance']);
  final String title;
  final String hint;
  final String channelId;
  final String channelName;
  final String channelDescription;
  final String sound;
  var importance = Importance.high;
  switch (read(const ['type', 'notification_type', 'notificationType'])) {
    case 'NearByOrders':
      title = merchant.isEmpty
          ? 'New order nearby'
          : 'New order from $merchant';
      hint = 'Tap to view and accept';
      channelId = 'nearby_orders_channel';
      channelName = 'Nearby Orders';
      channelDescription = 'Notifications for nearby orders';
      sound = 'nearby_order';
      break;
    case 'OrderCancelled':
      title = 'Order cancelled';
      hint = 'Please check your order list';
      channelId = 'order_cancellation_channel';
      channelName = 'Order Cancelled';
      channelDescription = 'Notifications for cancelled orders';
      sound = 'order_cancelled';
      importance = Importance.max;
      break;
    default:
      title = 'Order update';
      hint = 'Tap to view the order';
      channelId = 'assigned_new_order_channel';
      channelName = 'New Orders';
      channelDescription = 'Notifications for new assigned orders';
      sound = 'new_order';
  }

  final details = [
    if (orderRef.isNotEmpty) '#$orderRef',
    if (distance.isNotEmpty)
      double.tryParse(distance) == null ? distance : '$distance km',
    hint,
  ].join(' · ');

  return (
    // Same id for the same order, so a newer push replaces the older one.
    id: orderRef.isEmpty
        ? DateTime.now().millisecondsSinceEpoch.remainder(100000)
        : orderRef.codeUnits.fold(
            7,
            (hash, unit) => (hash * 31 + unit) & 0x3fffffff,
          ),
    title: sentTitle.isEmpty ? title : sentTitle,
    // A title sent without a body and order number needs no made-up text.
    body: sentBody.isNotEmpty
        ? sentBody
        : (orderRef.isEmpty ? '' : details),
    channelId: channelId,
    channelName: channelName,
    channelDescription: channelDescription,
    importance: importance,
    sound: sound,
    // The tap handler opens the order from awb_number.
    payload: {...data, if (orderRef.isNotEmpty) 'awb_number': orderRef},
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await GetStorage.init();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  FirebaseMessaging.onBackgroundMessage(
    firebaseMessagingBackgroundHandler,
  );

  Get.put(FirebaseMessagingController(),
    permanent: true,
  );

  FlutterError.onError = (FlutterErrorDetails errorDetails) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(
      error,
      stack,
      fatal: true,
    );
    return true;
  };

  await Get.putAsync<UserRepository>(
        () async {
      final db = await $FloorAppDatabase
          .databaseBuilder('app_database.db')
          .build();

      return FloorUserRepository(db);
    },
    permanent: true,
  );

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (context, child) {
        return GetMaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Carson Drop-it',
          themeMode: _initialThemeMode(),
          theme: AppThemes.light,
          darkTheme: AppThemes.dark,
          getPages: AppPages.routes,
          home: UpgradeAlert(
            barrierDismissible: false,
            dialogStyle: UpgradeDialogStyle.material,
            showIgnore: false,
            showLater: false,
            child: const SplashScreen(),
          ),
        );
      },
    );
  }

  ThemeMode _initialThemeMode() {
    final saved = box.read<String>(THEME_MODE_KEY);
    if (saved == 'dark') return ThemeMode.dark;
    if (saved == 'light') return ThemeMode.light;
    return ThemeMode.system;
  }
}
