import 'package:flutter/material.dart';
import '../screens/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/pending_approval_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/zerodha_settings_screen.dart';
import '../screens/stock_detail/stock_detail_screen.dart';
import '../screens/admin/admin_panel_screen.dart';

class AppRoutes {
  static const String splash          = '/';
  static const String login           = '/login';
  static const String home            = '/home';
  static const String settings        = '/settings';
  static const String zerodhaSettings = '/zerodha-settings';
  static const String niftyOptions    = '/nifty-options';
  static const String stockDetail     = '/stock-detail';
  static const String stockSignalDetail = '/stock-signal-detail';
  static const String pendingApproval = '/pending-approval';
  static const String adminPanel      = '/admin-panel';

  static Map<String, WidgetBuilder> get routes => {
        splash:          (context) => const SplashScreen(),
        login:           (context) => const LoginScreen(),
        home:            (context) => const HomeScreen(),
        settings:        (context) => const SettingsScreen(),
        zerodhaSettings: (context) => const ZerodhaSettingsScreen(),
        stockDetail:     (context) => const StockDetailScreen(),
        stockSignalDetail: (context) => const StockDetailScreen(),
        pendingApproval: (context) => const PendingApprovalScreen(),
        adminPanel:      (context) => const AdminPanelScreen(),
      };
}
