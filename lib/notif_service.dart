import 'dart:io' show Platform;
import 'package:flutter/services.dart';
import 'models.dart';
import 'logic.dart';
import 'notif_parser.dart';
import 'i18n.dart';

/// ─────────────────────────────────────────────────────────────
/// Baca notifikasi pembayaran (Android) -> kotak "Menunggu konfirmasi".
/// Semua diproses di HP; tidak ada yang dikirim ke internet.
/// ─────────────────────────────────────────────────────────────

const int _maxPending = 100;
// Notifikasi yang sama persis (tampil lalu diperbarui) datang beruntun dalam
// hitungan detik. Jangan terlalu lama, supaya dua pembayaran sungguhan dengan
// nominal & kategori sama (mis. 2x belanja Rp50.000) tidak ikut terbuang.
const int _dupWindowMs = 10 * 1000;

/// Catatan diagnosa (hanya di memori): apa yang terjadi pada tiap notifikasi.
class NotifLog {
  static final List<String> lines = [];
  static bool listening = false;
  static void add(String msg) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    lines.add('${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $msg');
    if (lines.length > 20) lines.removeAt(0);
  }
}

/// Pastikan daftar aplikasi sumber terisi (sekali, saat pertama dipakai).
void ensureDefaultSources(AppData data) {
  if (data.notifSources.isNotEmpty) return;
  for (final s in defaultNotifSources) {
    data.notifSources.add(NotifSource(pkg: s[0], label: s[1]));
  }
}

/// Kantong untuk sebuah sumber: pilihan user, atau tebak dari nama kantong
/// (mis. aplikasi "BCA" -> kantong berlabel "BCA"). null bila tak ketemu.
String? resolveSourceAccount(AppData data, NotifSource src) {
  if (data.mode == 'unemployed') return null;
  final accs = data.employed.accounts.where((a) => !a.isSavings).toList();
  if (src.accountId != null && accs.any((a) => a.id == src.accountId)) return src.accountId;
  final key = src.label.toLowerCase();
  for (final a in accs) {
    final l = a.label.toLowerCase();
    if (l.contains(key) || key.contains(l)) return a.id;
  }
  return null;
}

/// Proses satu notifikasi. true kalau data berubah (perlu disimpan).
bool ingestNotification(
  AppData data, {
  required String? pkg,
  required String? title,
  required String? text,
  DateTime? now,
}) {
  if (pkg == null || pkg.isEmpty) return false;
  final t = now ?? DateTime.now();
  final ms = t.millisecondsSinceEpoch;
  final blob = '${title ?? ''} ${text ?? ''}';

  NotifSource? src;
  for (final s in data.notifSources) {
    if (s.pkg == pkg) src = s;
  }
  // Aplikasi terdaftar: nominal tanpa "Rp" (mis. "bertambah 25.000") ikut dihitung.
  final hasAmount = hasMoneyAmount(blob, loose: src != null);

  if (src == null) {
    // Aplikasi lain: hanya catat NAMA PAKET-nya bila notifikasinya memuat
    // nominal, supaya bisa ditambahkan lewat Pengaturan. Isi tidak disimpan.
    if (hasAmount && pkg != 'android') {
      NotifLog.add(tr('$pkg: aplikasi belum terdaftar', '$pkg: app not registered'));
      if (!data.unknownPkgs.contains(pkg) && data.unknownPkgs.length < 20) {
        data.unknownPkgs.add(pkg);
        return true;
      }
    }
    return false;
  }
  if (!src.enabled) {
    NotifLog.add(tr('${src.label}: dilewati (dimatikan)', '${src.label}: skipped (turned off)'));
    return false;
  }

  final p = parseNotification(
    title: title,
    text: text,
    extraExpense: src.expWords,
    extraIncome: src.incWords,
    noteRegex: src.noteRegex,
    looseAmount: true,
  );
  if (p == null) {
    if (!hasAmount) {
      NotifLog.add(tr('${src.label}: bukan transaksi (tanpa nominal)', '${src.label}: not a transaction (no amount)'));
      return false;
    }
    // Memuat nominal tapi tidak terbaca: simpan (maks 10) supaya bisa diajari.
    final t0 = title ?? '';
    final x0 = text ?? '';
    // ...kecuali iklan / OTP: cukup dicatat di log, tidak perlu diajari.
    if (looksLikePromo(t0, x0)) {
      NotifLog.add(tr('${src.label}: iklan, dilewati', '${src.label}: ad, skipped'));
      return false;
    }
    final dup = data.missed.any((m) => m.pkg == pkg && m.title == t0 && m.text == x0);
    NotifLog.add(tr('${src.label}: tidak terbaca, perlu aturan', '${src.label}: not understood, needs a rule'));
    if (!dup) {
      data.missed.add(MissedNotif(pkg: pkg, title: t0, text: x0));
      if (data.missed.length > 10) data.missed.removeAt(0);
      return true;
    }
    return false;
  }

  // buang duplikat persis (isi notifikasi sama, datang beruntun dalam detik)
  final key = '$pkg:${(title ?? '').hashCode}:${(text ?? '').hashCode}';
  data.recentKeys.removeWhere((k) {
    final i = k.lastIndexOf('|');
    final km = int.tryParse(k.substring(i + 1)) ?? 0;
    return ms - km > _dupWindowMs;
  });
  for (final k in data.recentKeys) {
    if (k.startsWith('$key|')) {
      NotifLog.add(tr('${src.label}: duplikat, dibuang', '${src.label}: duplicate, discarded'));
      return false;
    }
  }
  data.recentKeys.add('$key|$ms');

  final accountId = resolveSourceAccount(data, src);
  data.pending.add(PendingTx(
    pkg: pkg,
    sourceLabel: src.label,
    type: p.type,
    amount: p.amount,
    note: p.note,
    accountId: accountId,
    // tebak pos dari catatan (nama merchant / riwayat); bisa diganti saat konfirmasi
    itemId: p.type == 'expense' ? guessItemId(data, p.note, data.mode) : null,
    date: isoDate(t),
  ));
  NotifLog.add(tr('${src.label}: masuk antrean (${p.type == 'expense' ? '-' : '+'}${p.amount.round()})', '${src.label}: queued (${p.type == 'expense' ? '-' : '+'}${p.amount.round()})'));
  if (data.pending.length > _maxPending) {
    data.pending.removeRange(0, data.pending.length - _maxPending);
  }
  return true;
}

/// Jadikan transaksi sungguhan, lalu hapus dari antrean.
void confirmPending(
  AppData data,
  PendingTx p, {
  String? type,
  double? amount,
  String? note,
  String? accountId,
  String? toAccountId,
  String? itemId,
  bool keepItem = true,
}) {
  final tp = type ?? p.type;
  // keepItem=false: pengguna sengaja memilih "Tanpa pos" di dialog
  final item = keepItem ? (itemId ?? p.itemId) : itemId;
  final amt = amount ?? p.amount;
  final nt = (note ?? p.note).trim().isEmpty ? p.sourceLabel : (note ?? p.note).trim();
  final acc = accountId ?? p.accountId;
  if (tp == 'transfer' && data.mode == 'employed' && acc != null && toAccountId != null && acc != toAccountId) {
    transferBetweenAccounts(data,
        fromAccountId: acc,
        toAccountId: toAccountId,
        amount: amt,
        note: nt,
        date: p.date);
  } else if (tp == 'income') {
    addIncome(data, amount: amt, note: nt, date: p.date, accountId: acc);
  } else {
    addManualExpense(data, amount: amt, note: nt, itemId: item, accountId: acc, date: p.date);
  }
  data.pending.removeWhere((x) => x.id == p.id);
}

/// Buang iklan yang terlanjur masuk "Belum terbaca" (dari versi sebelumnya).
/// true kalau ada yang dibuang.
bool cleanMissedPromos(AppData data) {
  final before = data.missed.length;
  data.missed.removeWhere((m) => looksLikePromo(m.title, m.text));
  return data.missed.length != before;
}

/// Satu notifikasi yang ditangkap layanan native dan menunggu diproses.
class QueuedNotif {
  final String pkg;
  final String title;
  final String text;
  final DateTime time;
  QueuedNotif(this.pkg, this.title, this.text, this.time);
}

/// Status layanan latar belakang (untuk layar diagnosa).
class NotifStatus {
  final bool permission; // akses notifikasi diberikan
  final bool connected; // pendengar sedang tersambung ke Android
  final bool service; // notifikasi tetap (foreground service) jalan
  final bool battery; // dikecualikan dari penghemat baterai
  final bool postNotif; // izin menampilkan notifikasi (Android 13+)
  final bool isXiaomi;
  final int queue;
  final int total;
  final DateTime? lastTime;
  final String lastPkg;
  const NotifStatus({
    this.permission = false,
    this.connected = false,
    this.service = false,
    this.battery = false,
    this.postNotif = false,
    this.isXiaomi = false,
    this.queue = 0,
    this.total = 0,
    this.lastTime,
    this.lastPkg = '',
  });
}

/// Jembatan ke layanan native Android (DuitkuNotifListener + KeepAliveService).
///
/// Notifikasi ditangkap oleh layanan native dan disimpan ke antrean di file,
/// jadi tetap aman walaupun tampilan app sedang ditutup / dimatikan sistem.
/// Dart cukup mengambil antrean saat app aktif.
class NotifListener {
  static const _m = MethodChannel('duitku/notif');
  static const _e = EventChannel('duitku/notif_events');

  static bool get supported => Platform.isAndroid;

  static Future<T?> _call<T>(String method, [Map<String, dynamic>? args]) async {
    if (!supported) return null;
    try {
      return await _m.invokeMethod<T>(method, args);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasPermission() async => (await _call<bool>('hasPermission')) ?? false;

  /// Membuka layar "Akses notifikasi" milik Android.
  static Future<bool> requestPermission() async => (await _call<bool>('requestPermission')) ?? false;

  /// Nyalakan / matikan layanan latar belakang + notifikasi tetap.
  static Future<void> setEnabled(bool on) => _call('setEnabled', {'on': on});

  /// Pengingat harian (jam dalam menit sejak 00:00).
  static Future<void> setReminder(bool on, int minutes) =>
      _call('setReminder', {'on': on, 'minutes': minutes});

  /// Bahasa teks notifikasi tetap ('id' / 'en').
  static Future<void> setLang(String lang) => _call('setLang', {'lang': lang});

  /// Kirim daftar aplikasi terdaftar & aktif ke layanan native. Semua
  /// notifikasi dari aplikasi ini diteruskan (tidak disaring "Rp" di native).
  static Future<void> syncSources(AppData d) => _call('setSources', {
        'pkgs': [for (final s in d.notifSources) if (s.enabled) s.pkg],
      });

  static Future<void> requestPostNotif() => _call('requestPostNotif');
  static Future<void> openBattery() => _call('openBattery');
  static Future<void> openAutostart() => _call('openAutostart');
  static Future<void> openAppInfo() => _call('openAppInfo');
  static Future<void> rebind() => _call('rebind');

  static Future<NotifStatus> status() async {
    final m = await _call<Map>('status');
    if (m == null) return const NotifStatus();
    final lt = (m['lastTime'] as num?)?.toInt() ?? 0;
    return NotifStatus(
      permission: m['permission'] == true,
      connected: m['connected'] == true,
      service: m['service'] == true,
      battery: m['battery'] == true,
      postNotif: m['postNotif'] == true,
      isXiaomi: m['isXiaomi'] == true,
      queue: (m['queue'] as num?)?.toInt() ?? 0,
      total: (m['total'] as num?)?.toInt() ?? 0,
      lastTime: lt > 0 ? DateTime.fromMillisecondsSinceEpoch(lt) : null,
      lastPkg: (m['lastPkg'] as String?) ?? '',
    );
  }

  /// Ambil isi antrean (tanpa menghapus). Panggil [ackQueue] setelah disimpan.
  static Future<List<QueuedNotif>> readQueue() async {
    final list = await _call<List>('readQueue');
    if (list == null) return [];
    return [
      for (final raw in list)
        if (raw is Map)
          QueuedNotif(
            (raw['pkg'] as String?) ?? '',
            (raw['title'] as String?) ?? '',
            (raw['text'] as String?) ?? '',
            DateTime.fromMillisecondsSinceEpoch(
                (raw['time'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
          ),
    ];
  }

  static Future<void> ackQueue(int n) => _call('ackQueue', {'n': n});

  /// "Colekan" tiap ada notifikasi baru masuk antrean (selama app hidup).
  static Stream<dynamic>? events() {
    if (!supported) return null;
    return _e.receiveBroadcastStream();
  }
}
