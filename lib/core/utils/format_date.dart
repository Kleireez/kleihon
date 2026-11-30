String _two(int value) => value.toString().padLeft(2, '0');

/// Tanggal singkat dd/MM/yyyy dalam waktu lokal.
String formatShortDate(DateTime date) {
  final local = date.toLocal();
  return '${_two(local.day)}/${_two(local.month)}/${local.year}';
}

/// Jam HH:mm dalam waktu lokal.
String formatTimeOfDay(DateTime date) {
  final local = date.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Batas waktu tampilan relatif. Lebih lama dari ini memakai tanggal biasa.
const Duration relativeTimeWindow = Duration(days: 7);

/// Waktu relatif seperti "10 menit lalu" atau "1 jam lalu". Untuk waktu
/// yang lebih lama dari [relativeTimeWindow], kembali ke tanggal singkat.
String formatRelativeTime(DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(date);

  // Waktu di masa depan (jam perangkat/sumber berbeda) dianggap baru saja.
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff < relativeTimeWindow) return '${diff.inDays} hari lalu';
  return formatShortDate(date);
}
