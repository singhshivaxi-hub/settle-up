import 'package:flutter/material.dart';

/// Single source of truth for icons. Every icon in the app is a Material *rounded*
/// icon so the visual language stays consistent across Android, iOS and Web.
abstract final class AppIcons {
  // Navigation
  static const groups = Icons.groups_rounded;
  static const friends = Icons.person_rounded;
  static const activity = Icons.notifications_rounded;
  static const insights = Icons.insights_rounded;
  static const account = Icons.account_circle_rounded;

  // Actions
  static const add = Icons.add_rounded;
  static const addExpense = Icons.receipt_long_rounded;
  static const addPerson = Icons.person_add_alt_1_rounded;
  static const settle = Icons.handshake_rounded;
  static const edit = Icons.edit_rounded;
  static const delete = Icons.delete_outline_rounded;
  static const settings = Icons.settings_rounded;
  static const export = Icons.ios_share_rounded;
  static const balances = Icons.account_balance_wallet_rounded;
  static const receipt = Icons.photo_camera_rounded;
  static const comment = Icons.chat_bubble_outline_rounded;
  static const send = Icons.send_rounded;
  static const calendar = Icons.calendar_today_rounded;
  static const notes = Icons.notes_rounded;
  static const repeat = Icons.repeat_rounded;
  static const currency = Icons.currency_exchange_rounded;
  static const logout = Icons.logout_rounded;
  static const theme = Icons.dark_mode_rounded;
  static const server = Icons.dns_rounded;
  static const email = Icons.alternate_email_rounded;
  static const phone = Icons.phone_iphone_rounded;
  static const lock = Icons.lock_rounded;
  static const guest = Icons.person_outline_rounded;
  static const arrowRight = Icons.arrow_forward_rounded;
  static const chevron = Icons.chevron_right_rounded;
  static const check = Icons.check_circle_rounded;
  static const close = Icons.close_rounded;
  static const error = Icons.error_outline_rounded;
  static const empty = Icons.inbox_rounded;
  static const payment = Icons.payments_rounded;
  static const pie = Icons.donut_large_rounded;
  static const simplify = Icons.auto_fix_high_rounded;

  /// Expense category icons (keys match `categories.icon` on the server).
  static const Map<String, IconData> category = {
    'receipt_long': Icons.receipt_long_rounded,
    'restaurant': Icons.restaurant_rounded,
    'local_grocery_store': Icons.local_grocery_store_rounded,
    'local_cafe': Icons.local_cafe_rounded,
    'local_bar': Icons.local_bar_rounded,
    'home': Icons.home_rounded,
    'bolt': Icons.bolt_rounded,
    'wifi': Icons.wifi_rounded,
    'water_drop': Icons.water_drop_rounded,
    'phone_android': Icons.phone_android_rounded,
    'cleaning_services': Icons.cleaning_services_rounded,
    'build': Icons.build_rounded,
    'flight': Icons.flight_rounded,
    'local_taxi': Icons.local_taxi_rounded,
    'local_gas_station': Icons.local_gas_station_rounded,
    'directions_car': Icons.directions_car_rounded,
    'hotel': Icons.hotel_rounded,
    'shopping_bag': Icons.shopping_bag_rounded,
    'movie': Icons.movie_rounded,
    'sports_esports': Icons.sports_esports_rounded,
    'medical_services': Icons.medical_services_rounded,
    'fitness_center': Icons.fitness_center_rounded,
    'card_giftcard': Icons.card_giftcard_rounded,
    'school': Icons.school_rounded,
    'pets': Icons.pets_rounded,
  };

  static IconData forCategory(String? icon) => category[icon] ?? Icons.receipt_long_rounded;

  /// Group type icons (keys match the server's GroupType enum).
  static const Map<String, IconData> groupType = {
    'TRIP': Icons.flight_takeoff_rounded,
    'HOME': Icons.cottage_rounded,
    'COUPLE': Icons.favorite_rounded,
    'OTHER': Icons.groups_rounded,
  };

  static IconData forGroupType(String? type) => groupType[type] ?? Icons.groups_rounded;

  static const Map<String, IconData> paymentMethod = {
    'cash': Icons.payments_rounded,
    'upi': Icons.qr_code_2_rounded,
    'bank': Icons.account_balance_rounded,
    'card': Icons.credit_card_rounded,
    'other': Icons.more_horiz_rounded,
  };
}
