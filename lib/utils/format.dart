import 'package:intl/intl.dart';

final DateFormat _fmt = DateFormat('yyyy-MM-dd');

String formatDate(DateTime? date) =>
    date == null ? '—' : _fmt.format(date);

String formatMoney(num value) => '¥${value.toStringAsFixed(2)}';

/// 从购入日到丢弃日（或今天）的天数
int daysWith(DateTime purchaseDate, DateTime? discardDate) {
  final end = discardDate ?? DateTime.now();
  final d = end.difference(purchaseDate).inDays;
  return d < 0 ? 0 : d;
}
