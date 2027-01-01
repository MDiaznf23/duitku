/// ─────────────────────────────────────────────────────────────
/// Pembaca teks notifikasi pembayaran (murni Dart, tanpa Flutter).
///
/// Sengaja dibuat umum: cari nominal "Rp ...", tebak arah (keluar / masuk)
/// dari kata kunci, lalu ambil nama tujuan bila ada. Hasilnya TIDAK langsung
/// jadi transaksi, melainkan masuk kotak "Menunggu konfirmasi" dulu, jadi
/// salah baca tidak merusak saldo. Aturan per aplikasi bisa diperhalus nanti
/// kalau sudah ada contoh teks notifikasi aslinya.
/// ─────────────────────────────────────────────────────────────
class ParsedTx {
  final String type; // 'expense' | 'income'
  final double amount;
  final String note;
  const ParsedTx({required this.type, required this.amount, required this.note});
}

/// Aplikasi yang notifikasinya dibaca secara bawaan.
const List<List<String>> defaultNotifSources = [
  // [package, label]
  ['com.shopee.id', 'Shopee'],
  ['com.bcadigital.blu', 'blu'],
  ['com.bca', 'BCA'],
  ['com.bsm.activity2', 'BSI'],
];

// Kata yang jelas menandakan uang KELUAR dari pemilik HP.
const List<String> _expenseWords = [
  'pembayaran',
  'membayar',
  'dibayar',
  'bayar ',
  'pembelian',
  'pengeluaran',
  'debit',
  'transfer ke',
  'transfer berhasil',
  'tarik tunai',
  'qris',
  'belanja',
  'dikirim ke',
  'purchase',
  'payment',
  'top up',
  'topup',
  'isi saldo',
];

// Kata yang jelas menandakan uang MASUK.
const List<String> _incomeWords = [
  'menerima',
  'pemasukan',
  'diterima',
  'dana masuk',
  'uang masuk',
  'saldo masuk',
  'saldo bertambah',
  'transfer masuk',
  'top up berhasil',
  'isi saldo berhasil',
  'kredit',
  'refund',
  'pengembalian dana',
  'dikembalikan',
  'cashback diterima',
  'received',
];

// Notifikasi yang pasti bukan transaksi.
final RegExp _alwaysIgnore = RegExp(
  r'otp|kode verifikasi|kode rahasia|jangan (?:berikan|bagikan)|flash sale|'
  r'jatuh tempo|password|kata sandi',
  caseSensitive: false,
);

// Notifikasi iklan; diabaikan kalau tidak ada kata transaksi yang jelas.
final RegExp _promo = RegExp(
  r'promo|voucher|diskon|gratis ongkir|hemat|klaim|dapatkan|penawaran|undian',
  caseSensitive: false,
);

// Tanda iklan yang lebih luas, khusus untuk menyaring daftar "Belum terbaca"
// (tidak dipakai untuk membaca transaksi, supaya tidak ada transaksi asli
// yang ikut terbuang).
final RegExp _promoWide = RegExp(
  r'promo|voucher|diskon|gratis|ongkir|hemat|klaim|dapatkan|dapetin|penawaran|undian|'
  r'kejutan|bonus|kesempatan|koin|koleksi|cashback s\.?d|s\.?d\.? ?rp|s&k|syarat|'
  r'pinjaman|spinjam|paylater|limit|myads|kirim stop|tukarkan|berlaku|flash|sale',
  caseSensitive: false,
);

/// true kalau notifikasi jelas iklan / OTP, jadi tidak perlu masuk
/// "Belum terbaca". Notifikasi dengan bukti transaksi (berhasil, diterima)
/// tidak dianggap iklan walau ada kata "yuk" atau "cek sekarang".
bool looksLikePromo(String title, String text) {
  final low = _normalizeSpaces('$title. $text').toLowerCase();
  if (_alwaysIgnore.hasMatch(low)) return true;
  if (!_promoWide.hasMatch(low)) return false;
  return !(low.contains('berhasil') || low.contains('diterima') || low.contains('menerima'));
}

// Nominal dengan awalan: "Rp25.000", "Rp. 25.000", "Rp-25.000", "Rp: 25.000",
// "IDR 25,000", plus singkatan "Rp25rb", "Rp 1,5jt", "Rp50k".
final RegExp _amountRe = RegExp(
  r'(?:Rp|IDR)\s*[.:\-]?\s*([0-9][0-9.,]*)(?:\s*(rb|ribu|k|jt|juta)\b)?',
  caseSensitive: false,
);

// Nominal dengan akhiran: "25.000 rupiah", "25 ribu rupiah".
final RegExp _amountSuffixRe = RegExp(
  r'([0-9][0-9.,]*)\s*(?:(rb|ribu|jt|juta)\s*)?rupiah\b',
  caseSensitive: false,
);

// Tanpa Rp sama sekali, hanya untuk aplikasi yang sudah didaftarkan:
// angka berpemisah ribuan titik, mis. "Saldo bertambah 25.000".
// Jam (12.30) dan tanggal (05.12.2026) tidak cocok karena kelompoknya bukan 3 digit.
final RegExp _amountLooseRe = RegExp(r'(?<![0-9.,/:])([0-9]{1,3}(?:\.[0-9]{3})+)(?![0-9/:]|,[0-9])');

/// Spasi khusus (non-breaking space dll) dijadikan spasi biasa.
String _normalizeSpaces(String s) => s
    .replaceAll(' ', ' ')
    .replaceAll(' ', ' ')
    .replaceAll(' ', ' ')
    .replaceAll(' ', ' ')
    .replaceAll('​', '');

double _multiplier(String? unit) {
  switch (unit?.toLowerCase()) {
    case 'rb':
    case 'ribu':
    case 'k':
      return 1000;
    case 'jt':
    case 'juta':
      return 1000000;
    default:
      return 1;
  }
}

/// Apakah teks memuat nominal uang. [loose] = terima juga angka tanpa "Rp"
/// (hanya dipakai untuk aplikasi yang sudah didaftarkan).
bool hasMoneyAmount(String text, {bool loose = false}) {
  final s = _normalizeSpaces(text);
  if (_amountRe.hasMatch(s) || _amountSuffixRe.hasMatch(s)) return true;
  return loose && _amountLooseRe.hasMatch(s);
}

/// "25.000" -> 25000, "1.250.000,50" -> 1250000.5, "25,000.00" -> 25000.
double? parseRupiah(String raw) {
  var s = raw.trim().replaceAll(RegExp(r'[^0-9.,]'), '');
  // buang tanda baca di ujung ("Rp25.000." di akhir kalimat)
  s = s.replaceAll(RegExp(r'[.,]+$'), '');
  if (s.isEmpty) return null;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  String intPart = s;
  String frac = '';
  final sepIdx = lastDot > lastComma ? lastDot : lastComma;
  if (sepIdx >= 0) {
    final after = s.length - sepIdx - 1;
    final both = lastDot >= 0 && lastComma >= 0;
    // pemisah terakhir dianggap desimal bila (ada dua jenis pemisah) atau
    // (hanya satu pemisah, muncul sekali, dan diikuti 1-2 digit)
    final onlyOnce = s.split(s[sepIdx]).length == 2;
    if (both || (onlyOnce && after >= 1 && after <= 2)) {
      intPart = s.substring(0, sepIdx);
      frac = s.substring(sepIdx + 1);
    }
  }
  intPart = intPart.replaceAll(RegExp(r'[.,]'), '');
  final v = double.tryParse(frac.isEmpty ? intPart : '$intPart.$frac');
  if (v == null || v <= 0) return null;
  return v;
}

/// Nominal transaksi: nominal pertama yang bukan "saldo" / "sisa" / "biaya".
/// Urutan: pakai "Rp/IDR", lalu "... rupiah", lalu (kalau [loose]) angka tanpa Rp.
double? _pickAmount(String text, {bool loose = false}) {
  bool skip(int start) {
    final before = text.substring(start < 18 ? 0 : start - 18, start).toLowerCase();
    // "Saldo bertambah 25.000" / "saldo masuk Rp.." = transaksinya sendiri, jangan dilewati
    if (before.contains('bertambah') || before.contains('masuk') || before.contains('top up')) {
      return false;
    }
    return before.contains('saldo') ||
        before.contains('sisa') ||
        before.contains('biaya') ||
        before.contains('admin') ||
        before.contains('fee');
  }

  double? scan(RegExp re, {bool unit = true}) {
    for (final m in re.allMatches(text)) {
      if (skip(m.start)) continue;
      final v = parseRupiah(m.group(1)!);
      if (v == null) continue;
      return unit && m.groupCount >= 2 ? v * _multiplier(m.group(2)) : v;
    }
    return null;
  }

  return scan(_amountRe) ??
      scan(_amountSuffixRe) ??
      (loose ? scan(_amountLooseRe, unit: false) : null);
}

String _tidy(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Nama tujuan / pengirim, mis. "Warung Bu Sari" dari
/// "Pembayaran QRIS ke Warung Bu Sari berhasil".
String? _pickParty(String text) {
  final re = RegExp(
    r"\b(?:ke|kepada|di|merchant|toko|dari|oleh)\s+([A-Z0-9][A-Za-z0-9 &'\-]{2,34}?)"
    r"(?=\s+(?:berhasil|sebesar|senilai|pada|tgl|tanggal|dengan|via|menggunakan|Rp|IDR)\b|[.,;:\n]|$)",
  );
  final m = re.firstMatch(text);
  if (m == null) return null;
  final v = _tidy(m.group(1)!);
  return v.length < 3 ? null : v;
}

/// Kembalikan null bila teks bukan transaksi uang.
ParsedTx? parseNotification({
  String? title,
  String? text,
  List<String> extraExpense = const [],
  List<String> extraIncome = const [],
  String noteRegex = '',

  /// true untuk aplikasi yang sudah didaftarkan: nominal tanpa "Rp" ikut dibaca.
  bool looseAmount = false,
}) {
  final t = _tidy(_normalizeSpaces(title ?? ''));
  final c = _tidy(_normalizeSpaces(text ?? ''));
  final full = _tidy('$t. $c');
  if (full.length < 5) return null;

  final low = full.toLowerCase();
  if (_alwaysIgnore.hasMatch(low)) return null;

  final amount = _pickAmount(full, loose: looseAmount);
  if (amount == null) return null;

  bool has(String w) => w.trim().isNotEmpty && low.contains(w.trim().toLowerCase());
  final isExp = _expenseWords.any(low.contains) || extraExpense.any(has);
  final isInc = _incomeWords.any(low.contains) || extraIncome.any(has);
  if (!isExp && !isInc) return null;
  // Iklan memakai kata transaksi juga ("bayar pakai QRIS, hemat Rp5.000"),
  // jadi minta bukti bahwa transaksinya benar terjadi.
  if (_promo.hasMatch(low) &&
      !(low.contains('berhasil') || low.contains('diterima') || low.contains('menerima'))) {
    return null;
  }

  // Kata keluar menang kalau dua-duanya ada ("pembayaran ... diterima merchant").
  final type = isExp ? 'expense' : 'income';

  // Pola buatan user (regex): grup 1 jadi catatan, kalau tidak ada grup ya seluruh cocokan.
  var custom = '';
  if (noteRegex.trim().isNotEmpty) {
    try {
      final m = RegExp(noteRegex.trim(), caseSensitive: false).firstMatch(full);
      if (m != null) custom = _tidy(m.groupCount >= 1 ? (m.group(1) ?? '') : m.group(0)!);
    } catch (_) {}
  }

  // Format "Financial Diary" m-BCA: "... dari X di kategori Y." -> "Y - X"
  var note = '';
  final cat = RegExp(r'kategori\s+([^.\n]+)', caseSensitive: false).firstMatch(c);
  if (cat != null) {
    note = _tidy(cat.group(1)!);
    final who = RegExp(r'\b(?:dari|ke)\s+(.+?)\s+di kategori', caseSensitive: false).firstMatch(c);
    if (who != null) note = '$note - ${_tidy(who.group(1)!)}';
  }
  if (custom.isNotEmpty) note = custom;
  if (note.isEmpty) note = _pickParty(c) ?? _pickParty(t) ?? '';
  if (note.isEmpty) {
    note = t.isNotEmpty ? t : (c.length > 40 ? c.substring(0, 40) : c);
  }
  if (note.length > 40) note = note.substring(0, 40);
  return ParsedTx(type: type, amount: amount, note: note);
}
