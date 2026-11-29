import 'package:intl/intl.dart';

/// Static currency metadata mirrored from the server seed – lets the UI format
/// amounts instantly without waiting for /meta/currencies.
class CurrencyMeta {
  const CurrencyMeta(this.code, this.name, this.symbol, this.decimals);

  final String code;
  final String name;
  final String symbol;
  final int decimals;

  static const all = <String, CurrencyMeta>{
    'INR': CurrencyMeta('INR', 'Indian Rupee', '₹', 2),
    'USD': CurrencyMeta('USD', 'US Dollar', r'$', 2),
    'EUR': CurrencyMeta('EUR', 'Euro', '€', 2),
    'GBP': CurrencyMeta('GBP', 'British Pound', '£', 2),
    'AED': CurrencyMeta('AED', 'UAE Dirham', 'AED ', 2),
    'SGD': CurrencyMeta('SGD', 'Singapore Dollar', r'S$', 2),
    'THB': CurrencyMeta('THB', 'Thai Baht', '฿', 2),
    'JPY': CurrencyMeta('JPY', 'Japanese Yen', '¥', 0),
    'AUD': CurrencyMeta('AUD', 'Australian Dollar', r'A$', 2),
    'CAD': CurrencyMeta('CAD', 'Canadian Dollar', r'C$', 2),
  };

  static CurrencyMeta of(String code) => all[code] ?? CurrencyMeta(code, code, '$code ', 2);
}

abstract final class MoneyFmt {
  static final _cache = <String, NumberFormat>{};

  static NumberFormat _fmt(String currency, {bool compact = false}) {
    final key = '$currency|$compact';
    return _cache.putIfAbsent(key, () {
      final m = CurrencyMeta.of(currency);
      final locale = currency == 'INR' ? 'en_IN' : 'en_US';
      return compact
          ? NumberFormat.compactCurrency(locale: locale, symbol: m.symbol, decimalDigits: 0)
          : NumberFormat.currency(locale: locale, symbol: m.symbol, decimalDigits: m.decimals);
    });
  }

  /// 123450, INR → ₹1,234.50   (always positive – callers decide on wording/colour)
  static String format(int minor, String currency, {bool compact = false}) {
    final m = CurrencyMeta.of(currency);
    final major = minor.abs() / _pow10(m.decimals);
    return _fmt(currency, compact: compact).format(major);
  }

  /// Plain number for text fields: 123450 → "1234.50" (or "1234.5" trimmed if [trim]).
  static String toInput(int minor, String currency) {
    final d = CurrencyMeta.of(currency).decimals;
    final s = (minor / _pow10(d)).toStringAsFixed(d);
    return s.contains('.') ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '') : s;
  }

  /// Parses user input ("1,234.5") into minor units; null if invalid.
  static int? parse(String input, String currency) {
    final cleaned = input.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    final v = double.tryParse(cleaned);
    if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
    return (v * _pow10(CurrencyMeta.of(currency).decimals)).round();
  }

  static int _pow10(int n) {
    var r = 1;
    for (var i = 0; i < n; i++) {
      r *= 10;
    }
    return r;
  }
}
