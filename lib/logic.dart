import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'i18n.dart';
import 'models.dart';

/// ─────────────────────────────────────────────────────────────
/// Helper umum
/// ─────────────────────────────────────────────────────────────

String fmt(num amount) {
  final isNeg = amount < 0;
  final intAmt = amount.abs().round();
  final str = intAmt.toString();
  final buffer = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    if (i > 0 && (str.length - i) % 3 == 0) buffer.write('.');
    buffer.write(str[i]);
  }
  return '${isNeg ? "-" : ""}Rp $buffer';
}

final DateFormat _isoFmt = DateFormat('yyyy-MM-dd');

String todayStr() => _isoFmt.format(DateTime.now());

String isoDate(DateTime d) => _isoFmt.format(d);

DateTime parseIso(String s) => DateTime.parse(s);

/// Python: date.weekday() -> Senin=0 ... Minggu=6
/// Dart:   DateTime.weekday -> Senin=1 ... Minggu=7
int pythonWeekday(DateTime d) => (d.weekday - 1) % 7;

List<HistoryEntry> historyOf(AppData data, [String? mode]) =>
    (mode ?? data.mode) == 'unemployed'
        ? data.unemployed.history
        : data.employed.history;

double balanceOf(AppData data, [String? mode]) =>
    (mode ?? data.mode) == 'unemployed'
        ? data.unemployed.totalBalance
        : data.employed.totalBalance;

Account _resolveAccount(EmployedData d, String? accountId) {
  if (accountId != null) {
    for (final a in d.accounts) {
      if (a.id == accountId) return a;
    }
  }
  return d.defaultAccount;
}

Account _resolveSavings(EmployedData d, String? accountId) {
  if (accountId != null) {
    for (final a in d.accounts) {
      if (a.id == accountId) return a;
    }
  }
  return d.defaultSavings;
}

void _addToBalance(AppData data, double delta, [String? mode, String? accountId]) {
  final m = mode ?? data.mode;
  if (m == 'unemployed') {
    data.unemployed.totalBalance += delta;
  } else {
    _resolveAccount(data.employed, accountId).balance += delta;
  }
}

/// Uang masuk ke satu kantong.
HistoryEntry addIncome(
  AppData data, {
  required double amount,
  required String note,
  String kind = 'normal',
  String? date,
  String? mode,
  String? accountId,
}) {
  final m = mode ?? data.mode;
  final resolvedAcc = m == 'unemployed' ? null : _resolveAccount(data.employed, accountId).id;
  final e = HistoryEntry(
    date: date ?? todayStr(),
    type: 'income',
    note: note,
    amount: amount,
    kind: kind,
    accountId: resolvedAcc,
  );
  _addToBalance(data, amount, m, resolvedAcc);
  historyOf(data, m).add(e);
  return e;
}

/// Uang keluar dari satu kantong.
HistoryEntry addExpense(
  AppData data, {
  required double amount,
  required String note,
  String? itemId,
  String kind = 'normal',
  String? date,
  String? mode,
  String? accountId,
}) {
  final m = mode ?? data.mode;
  final resolvedAcc = m == 'unemployed' ? null : _resolveAccount(data.employed, accountId).id;
  final e = HistoryEntry(
    date: date ?? todayStr(),
    type: 'expense',
    note: note,
    amount: amount,
    itemId: itemId,
    kind: kind,
    accountId: resolvedAcc,
  );
  _addToBalance(data, -amount, m, resolvedAcc);
  historyOf(data, m).add(e);
  return e;
}

void addSalary(AppData data, double amount, {String? accountId}) {
  final d = data.employed;
  final potongan = amount * d.savingsPercent / 100;
  d.salary = amount;
  d.lastSalaryDate = todayStr();
  addIncome(data, amount: amount, note: tr('Gaji masuk', 'Salary received'), kind: 'salary', accountId: accountId);
  if (potongan > 0) {
    transferToSavings(data, amount: potongan, note: tr('Potongan tabungan', 'Savings deduction'), fromAccountId: accountId);
  }
}

HistoryEntry transferBetweenAccounts(
  AppData data, {
  required String fromAccountId,
  required String toAccountId,
  required double amount,
  String? note,
  String? date,
}) {
  final d = data.employed;
  final from = _resolveAccount(d, fromAccountId);
  final to = _resolveAccount(d, toAccountId);
  final e = HistoryEntry(
    date: date ?? todayStr(),
    type: 'expense',
    note: note ?? tr('Pindah kantong', 'Wallet transfer'),
    amount: amount,
    kind: 'transfer',
    accountId: from.id,
    toAccountId: to.id,
  );
  from.balance -= amount;
  to.balance += amount;
  d.history.add(e);
  return e;
}

/// Pindahkan uang dari satu kantong ke tabungan.
HistoryEntry transferToSavings(
  AppData data, {
  required double amount,
  String? note,
  String? fromAccountId,
  String? toSavingsAccountId,
}) {
  final d = data.employed;
  final from = _resolveAccount(d, fromAccountId);
  final to = _resolveSavings(d, toSavingsAccountId);
  final e = HistoryEntry(
    date: todayStr(),
    type: 'expense',
    note: note ?? tr('Pindah ke tabungan', 'Moved to savings'),
    amount: amount,
    kind: 'transfer',
    accountId: from.id,
    toAccountId: to.id,
  );
  from.balance -= amount;
  to.balance += amount;
  d.history.add(e);
  return e;
}

/// Tarik uang dari tabungan ke satu kantong (talangan / ambil tabungan).
HistoryEntry withdrawFromSavings(
  AppData data, {
  required double amount,
  String? note,
  String? toAccountId,
  String? fromSavingsAccountId,
}) {
  final d = data.employed;
  final to = _resolveAccount(d, toAccountId);
  final from = _resolveSavings(d, fromSavingsAccountId);
  final e = HistoryEntry(
    date: todayStr(),
    type: 'income',
    note: note ?? tr('Ambil dari tabungan', 'Taken from savings'),
    amount: amount,
    kind: 'transfer',
    accountId: to.id,
    toAccountId: from.id,
  );
  from.balance -= amount;
  to.balance += amount;
  d.history.add(e);
  return e;
}

void setBalanceManual(AppData data, double newBalance, {String? mode, String? accountId}) {
  final m = mode ?? data.mode;
  final resolvedAcc = m == 'unemployed' ? null : _resolveAccount(data.employed, accountId).id;
  final current = m == 'unemployed'
      ? data.unemployed.totalBalance
      : data.employed.accountById(resolvedAcc).balance;
  final selisih = newBalance - current;
  _addToBalance(data, selisih, m, resolvedAcc);
  historyOf(data, m).add(HistoryEntry(
    date: todayStr(),
    type: selisih >= 0 ? 'income' : 'expense',
    note: tr('Set saldo manual', 'Manual balance set'),
    amount: selisih.abs(),
    kind: 'adjust',
    accountId: resolvedAcc,
  ));
}

/// ─────────────────────────────────────────────────────────────
/// HAPUS SATU TRANSAKSI
/// ─────────────────────────────────────────────────────────────
class DeleteResult {
  final bool ok;
  final String? reason;
  const DeleteResult(this.ok, [this.reason]);
}

/// Hapus satu entri riwayat berdasarkan id, 
DeleteResult deleteEntry(AppData data, String entryId, [String? mode]) {
  final m = mode ?? data.mode;
  final hist = historyOf(data, m);
  final idx = hist.indexWhere((h) => h.id == entryId);
  if (idx == -1) return DeleteResult(false, tr('Transaksi tidak ditemukan.', 'Transaction not found.'));

  final e = hist[idx];

  if (e.locked) {
    return DeleteResult(false,
        tr('Baris ini entri pembukuan otomatis dan tidak bisa dihapus sendiri. Hapus entri gaji induknya kalau memang mau dibatalkan.', 'This is an automatic bookkeeping entry and can\'t be deleted on its own. Delete its parent salary entry if you want to undo it.'));
  }
  if (e.kind == 'adjust') {
    return DeleteResult(false,
        tr('Set saldo manual tidak bisa dihapus, karena saldo sesudahnya sudah dipakai transaksi lain. Kalau angkanya salah, set saldo manual lagi dengan angka yang benar.', 'This manual balance set can\'t be deleted because later transactions depend on it. If the number is wrong, set the balance again with the right number.'));
  }

  // 1. balik efeknya ke saldo
  if (e.kind == 'transfer') {
    final d = data.employed;
    final accAcc = d.accountById(e.accountId);
    final toAcc = d.accountById(e.toAccountId);
    if (e.type == 'expense') {
      // accountId kehilangan, toAccountId menerima -> dibalik
      accAcc.balance += e.amount;
      toAcc.balance -= e.amount;
    } else {
      // accountId menerima, toAccountId kehilangan -> dibalik
      accAcc.balance -= e.amount;
      toAcc.balance += e.amount;
    }
  } else if (e.type == 'income') {
    _addToBalance(data, -e.amount, m, e.accountId);
  } else {
    _addToBalance(data, e.amount, m, e.accountId);
  }

  // 2. lepas centang checklist kalau entri ini berasal dari pos
  AllocItem? multiPos; // pos progres: status selesai dihitung ulang setelah hapus
  if (e.itemId != null) {
    final items = m == 'unemployed'
        ? data.unemployed.dailyAllocations
        : data.employed.operationals;
    for (final it in items) {
      if (it.id == e.itemId && it.multiEntry) multiPos = it;
    }
    final log = data.dailyLog[e.date];
    if (log != null && multiPos == null) log[e.itemId!] = false;

    for (final it in items) {
      if (it.id == e.itemId &&
          it.variableAmount &&
          it.recentAmounts.isNotEmpty &&
          it.recentAmounts.last == e.amount) {
        it.recentAmounts.removeLast();
        break;
      }
    }
  }

  hist.removeAt(idx);
  if (multiPos != null) _syncMultiDone(data, multiPos, m, e.date);

  // 3. kalau yang dihapus adalah gaji, ikut hapus potongan tabungannya
  //    dan mundurkan tanggal gajian ke entri gaji sebelumnya
  if (e.kind == 'salary') {
    final pair = hist.indexWhere((h) =>
        h.kind == 'transfer' &&
        h.type == 'expense' &&
        h.date == e.date &&
        (h.note.toLowerCase().startsWith('potongan tabungan') ||
            h.note.toLowerCase().startsWith('savings deduction')));
    if (pair != -1) {
      final p = hist[pair];
      final accAcc = data.employed.accountById(p.accountId);
      final toAcc = data.employed.accountById(p.toAccountId);
      accAcc.balance += p.amount;
      toAcc.balance -= p.amount;
      hist.removeAt(pair);
    }
    final prevSalary =
        hist.where((h) => h.kind == 'salary').map((h) => h.date).toList()
          ..sort();
    data.employed.lastSalaryDate =
        prevSalary.isEmpty ? null : prevSalary.last;
  }

  return const DeleteResult(true);
}

/// ─────────────────────────────────────────────────────────────
/// Apakah pos aktif hari ini — MODE PENGANGGURAN
/// ─────────────────────────────────────────────────────────────
bool opActiveTodayUnemployed(AppData data, AllocItem op) {
  final today = DateTime.now();
  final todayWd = pythonWeekday(today);

  if (op.freq == 'daily') {
    if (op.days == null || op.days!.isEmpty) return true;
    return op.days!.contains(todayWd);
  } else if (op.freq == 'interval') {
    if (op.multiEntry) return !progressComplete(data, op, 'unemployed');
    return _doneInWindow(data, op, 'unemployed') < op.freqCount;
  } else if (op.freq == 'period') {
    if (op.multiEntry) return !progressComplete(data, op, 'unemployed');
    final limit = op.freqCount;
    final firstDay = DateTime(today.year, today.month, 1);
    final lastDay = DateTime(today.year, today.month + 1, 0);
    int count = 0;
    DateTime d = firstDay;
    while (!d.isAfter(lastDay)) {
      if (data.dailyLog[isoDate(d)]?[op.id] == true) count++;
      d = d.add(const Duration(days: 1));
    }
    return count < limit;
  } else if (op.freq == 'biweekly') {
    if (!op.biweeklyDays.contains(todayWd)) return false;
    if (op.biweeklyAnchor == null) return true;
    final anchor = parseIso(op.biweeklyAnchor!);
    final weeksSince = today.difference(anchor).inDays ~/ 7;
    return weeksSince % op.biweeklyWeeks == 0;
  }
  return true;
}

/// ─────────────────────────────────────────────────────────────
/// Apakah pos aktif hari ini — MODE BEKERJA
/// ─────────────────────────────────────────────────────────────
bool opActiveToday(AppData data, AllocItem op) {
  final today = DateTime.now();
  final todayWd = pythonWeekday(today);

  if (op.freq == 'daily') {
    if (op.days == null || op.days!.isEmpty) return true;
    return op.days!.contains(todayWd);
  } else if (op.freq == 'interval') {
    if (op.multiEntry) return !progressComplete(data, op, 'employed');
    return _doneInWindow(data, op, 'employed') < op.freqCount;
  } else if (op.freq == 'period') {
    if (op.multiEntry) return !progressComplete(data, op, 'employed');
    final d = data.employed;
    final last = d.lastSalaryDate;
    if (last == null) return true;
    final start = parseIso(last);
    final since = today.difference(start).inDays;
    final scanDays = math.max(since + 1, d.salaryPeriodDays);
    int count = 0;
    for (int offset = 0; offset < scanDays; offset++) {
      final dt = start.add(Duration(days: offset));
      if (data.dailyLog[isoDate(dt)]?[op.id] == true) count++;
    }
    return count < op.freqCount;
  } else if (op.freq == 'biweekly') {
    if (!op.biweeklyDays.contains(todayWd)) return false;
    if (op.biweeklyAnchor == null) return true;
    final anchor = parseIso(op.biweeklyAnchor!);
    final weeksSince = today.difference(anchor).inDays ~/ 7;
    return weeksSince % op.biweeklyWeeks == 0;
  }
  return true;
}

/// (daysUntil, daysSince)
class SalaryDays {
  final int until;
  final int since;
  SalaryDays(this.until, this.since);
}

SalaryDays calcSalaryDays(EmployedData d) {
  final last = d.lastSalaryDate;
  if (last == null) return SalaryDays(d.salaryPeriodDays, 0);
  final since = DateTime.now().difference(parseIso(last)).inDays;
  return SalaryDays(
      math.max(0, d.salaryPeriodDays - since), math.min(since, d.salaryPeriodDays));
}

/// Estimasi total kebutuhan operasional per SATU PERIODE PENUH, dipakai untuk peringatan "operasional melebihi gaji".
double estimasiActiveOverPeriod(DateTime start, int period, List<AllocItem> ops) {
  double total = 0;
  for (final op in ops) {
    total += op.amount * activeCountOverPeriod(start, period, op);
  }
  return total;
}

/// Berapa kali satu pos jatuh dalam [period] hari mulai [start].
int activeCountOverPeriod(DateTime start, int period, AllocItem op) {
  final startWd = pythonWeekday(start);
  if (op.freq == 'period') return op.freqCount;
  if (op.freq == 'interval') {
    return (period / math.max(1, op.intervalDays)).ceil() * op.freqCount;
  }
  if (op.freq == 'biweekly') {
    final weeks = math.max(1, op.biweeklyWeeks);
    var n = 0;
    for (int offset = 0; offset < period; offset++) {
      if (op.biweeklyDays.contains((startWd + offset) % 7) && (offset ~/ 7) % weeks == 0) n++;
    }
    return n;
  }
  final days = op.days;
  if (days == null || days.isEmpty) return period;
  var n = 0;
  for (int offset = 0; offset < period; offset++) {
    if (days.contains((startWd + offset) % 7)) n++;
  }
  return n;
}

/// Rentang yang dipakai untuk menghitung "total alokasi" sebuah pos.
/// Mode Bekerja: satu periode gaji. Mode Pengangguran: 30 hari.
class AllocPeriod {
  final DateTime start;
  final int days;

  /// mis. "/ periode" atau "/ 30 hari"
  final String suffix;
  const AllocPeriod(this.start, this.days, this.suffix);

  int countOf(AllocItem op) => activeCountOverPeriod(start, days, op);
  double totalOf(AllocItem op) => op.amount * countOf(op);
}

AllocPeriod allocPeriodOf(AppData data, String mode) {
  if (mode == 'employed') {
    final d = data.employed;
    final days = d.salaryPeriodDays > 0 ? d.salaryPeriodDays : 30;
    final start = d.lastSalaryDate != null ? parseIso(d.lastSalaryDate!) : DateTime.now();
    return AllocPeriod(start, days, tr('/ periode', '/ period'));
  }
  return AllocPeriod(DateTime.now(), 30, tr('/ 30 hari', '/ 30 days'));
}

/// Peringatan: total operasional per periode > gaji yang bisa dipakai.
/// Return null kalau aman, atau pesan kalau overlimit.
String? warnIfOperasionalOverlimit(AppData data) {
  final d = data.employed;
  if (d.salary <= 0 || d.salaryPeriodDays <= 0) return null;
  final spendable = d.salary * (1 - d.savingsPercent / 100);
  final start = d.lastSalaryDate != null ? parseIso(d.lastSalaryDate!) : DateTime.now();
  final totalOps = estimasiActiveOverPeriod(start, d.salaryPeriodDays, d.operationals);
  if (totalOps > spendable) {
    final selisih = totalOps - spendable;
    return tr('Total operasional per periode:\n${fmt(totalOps)}\n\nGaji yang bisa dipakai (setelah tabungan):\n${fmt(spendable)}\n\nKelebihan: ${fmt(selisih)}\n\nPertimbangkan kurangi jatah beberapa pos.', 'Total spending items per period:\n${fmt(totalOps)}\n\nSpendable salary (after savings):\n${fmt(spendable)}\n\nOver by: ${fmt(selisih)}\n\nConsider lowering some item budgets.');
  }
  return null;
}

/// Estimasi kebutuhan operasional SISA PERIODE (dari hari ini sampai akhir periode gaji), dipakai untuk cek saldo & sembunyikan pos non-prioritas.
double _estimasiSisaPeriode(
  AppData data,
  List<AllocItem> ops,
  DateTime start,
  DateTime todayD,
  int period,
  int daysLeft, {
  bool skipCheckedToday = false,
}) {
  double total = 0;
  final todayWd = pythonWeekday(todayD);
  final logToday = data.dailyLog[isoDate(todayD)] ?? const <String, bool>{};
  for (final op in ops) {
    final sudahHariIni = skipCheckedToday && logToday[op.id] == true;
    if (op.freq == 'period') {
      final since = todayD.difference(start).inDays;
      final scanDays = math.max(since + 1, period);
      int count = 0;
      for (int offset = 0; offset < scanDays; offset++) {
        final dt = start.add(Duration(days: offset));
        if (data.dailyLog[isoDate(dt)]?[op.id] == true) count++;
      }
      if (op.multiEntry) {
        total += math.max(
            0.0, op.amount * op.freqCount - spentForItem(data, op, 'employed'));
      } else if (count < op.freqCount) {
        total += op.amount * (op.freqCount - count);
      }
    } else if (op.freq == 'interval') {
      final n = math.max(1, op.intervalDays);
      final ws = parseIso(progressWindowStart(data, op, 'employed'));
      final intoWindow = math.max(0, todayD.difference(ws).inDays);
      final daysToEnd = math.max(1, n - intoWindow);
      final need = op.multiEntry
          ? math.max(0.0,
              op.amount * op.freqCount - spentForItem(data, op, 'employed'))
          : op.amount *
              math.max(0, op.freqCount - _doneInWindow(data, op, 'employed'));
      final after = daysLeft - daysToEnd;
      final extra = after > 0 ? (after / n).ceil() : 0;
      total += need + extra * op.amount * op.freqCount;
    } else if (op.freq == 'biweekly') {
      final anchor = op.biweeklyAnchor != null ? parseIso(op.biweeklyAnchor!) : todayD;
      for (int offset = sudahHariIni ? 1 : 0; offset < daysLeft; offset++) {
        final dt = todayD.add(Duration(days: offset));
        final wd = pythonWeekday(dt);
        if (op.biweeklyDays.contains(wd) &&
            (dt.difference(anchor).inDays ~/ 7) % op.biweeklyWeeks == 0) {
          total += op.amount;
        }
      }
    } else {
      final days = op.days;
      final mulai = sudahHariIni ? 1 : 0;
      if (days == null || days.isEmpty) {
        total += op.amount * (daysLeft - mulai);
      } else {
        int cnt = 0;
        for (int offset = mulai; offset < daysLeft; offset++) {
          if (days.contains((todayWd + offset) % 7)) cnt++;
        }
        total += op.amount * cnt;
      }
    }
  }
  return total;
}

/// ─────────────────────────────────────────────────────────────
/// REKAP KEBUTUHAN SAMPAI GAJIAN BERIKUTNYA
/// ─────────────────────────────────────────────────────────────
class RekapKebutuhan {
  final double prioritas;
  final double nonPrioritas;
  final double saldo;
  final int daysLeft;

  const RekapKebutuhan({
    required this.prioritas,
    required this.nonPrioritas,
    required this.saldo,
    required this.daysLeft,
  });

  double get total => prioritas + nonPrioritas;

  /// Sisa saldo setelah semua kebutuhan sampai gajian ditutup.
  /// Negatif = memang kurang.
  double get sisaBebas => saldo - total;

  /// Sisa saldo kalau yang non-prioritas direm total.
  double get sisaKalauHematTotal => saldo - prioritas;

  /// Rata-rata uang bebas per hari sampai gajian.
  double get bebasPerHari => daysLeft > 0 ? sisaBebas / daysLeft : sisaBebas;

  bool get cukupSemua => sisaBebas >= 0;
  bool get cukupPrioritas => sisaKalauHematTotal >= 0;
}

RekapKebutuhan hitungRekapKebutuhan(AppData data) {
  final d = data.employed;
  final start =
      d.lastSalaryDate != null ? parseIso(d.lastSalaryDate!) : DateTime.now();
  final todayD = DateTime.now();
  final daysLeft = _daysLeftInPeriod(d, start, todayD);

  double est(List<AllocItem> ops) => _estimasiSisaPeriode(
        data,
        ops,
        start,
        todayD,
        d.salaryPeriodDays,
        daysLeft,
        skipCheckedToday: true,
      );

  return RekapKebutuhan(
    prioritas: est(d.operationals.where((o) => o.priority).toList()),
    nonPrioritas: est(d.operationals.where((o) => !o.priority).toList()),
    saldo: d.totalBalance,
    daysLeft: daysLeft,
  );
}

int _daysLeftInPeriod(EmployedData d, DateTime start, DateTime todayD) {
  final daysSinceStart = todayD.difference(start).inDays;
  return math.max(d.salaryPeriodDays - daysSinceStart, 1);
}

/// Daftar operasional yang tampil hari ini (menyembunyikan non-prioritas
List<AllocItem> visibleOperationalsToday(AppData data) {
  final d = data.employed;
  if (d.operationals.isEmpty) return [];
  if (d.totalBalance <= 0 || d.salary <= 0) return [];

  final activeOps = d.operationals.where((op) => opActiveToday(data, op)).toList();

  // pakai hitungan yang sama dengan kartu Rekap Kebutuhan
  if (!hitungRekapKebutuhan(data).cukupSemua) {
    return activeOps.where((op) => op.priority).toList();
  }
  return activeOps;
}

/// Hasil cek saldo operasional (dipakai untuk munculkan dialog di UI)
class SaldoCheckResult {
  final String type; // 'none' | 'limited' | 'talangan' | 'shortage' | 'critical'
  final String? message;
  SaldoCheckResult(this.type, this.message);
}

SaldoCheckResult checkSaldoOperasional(AppData data) {
  final d = data.employed;
  final today = todayStr();
  final log = data.dailyLog[today] ?? {};

  final start = d.lastSalaryDate != null ? parseIso(d.lastSalaryDate!) : DateTime.now();
  final todayD = DateTime.now();
  final daysLeft = _daysLeftInPeriod(d, start, todayD);

  final saldo = d.totalBalance;
  final savings = d.savingsBalance;

  final allOps = d.operationals
      .where((op) => opActiveToday(data, op) && log[op.id] != true)
      .toList();
  final nonPriorityOps = allOps.where((op) => !op.priority).toList();

  final estAll =
      _estimasiSisaPeriode(data, d.operationals, start, todayD, d.salaryPeriodDays, daysLeft);
  final estPriority = _estimasiSisaPeriode(
      data,
      d.operationals.where((o) => o.priority).toList(),
      start,
      todayD,
      d.salaryPeriodDays,
      daysLeft);

  if (saldo >= estAll) return SaldoCheckResult('none', null);

  if (saldo >= estPriority) {
    if (nonPriorityOps.isNotEmpty) {
      return SaldoCheckResult(
        'limited',
        tr('Saldo tidak cukup untuk semua operasional.\n\nEstimasi kebutuhan sampai akhir periode: ${fmt(estAll)}\nSaldo saat ini: ${fmt(saldo)}\n\nPos non-prioritas disembunyikan otomatis.', 'Balance is not enough for all items.\n\nEstimated needs until end of period: ${fmt(estAll)}\nCurrent balance: ${fmt(saldo)}\n\nNon-priority items are hidden automatically.'),
      );
    }
    return SaldoCheckResult('none', null);
  }

  final kekurangan = estPriority - saldo;
  final ambil = talanganAmount(kekurangan, savings, d.talanganStep);
  final stepInfo = d.talanganStep > 0
      ? tr('dibulatkan ke kelipatan ${fmt(d.talanganStep)}, seperti tarik tunai',
          'rounded up to a multiple of ${fmt(d.talanganStep)}, like an ATM withdrawal')
      : tr('persis sebesar kekurangan', 'exactly the shortfall');

  if (saldo + savings >= estPriority) {
    if (!d.autoTalangan) {
      // Talangan otomatis dimatikan: cukup beri tahu & sarankan nominal.
      return SaldoCheckResult(
        'shortage',
        tr(
          'Saldo utama tidak cukup untuk pos prioritas.\n\n'
              'Kekurangan: ${fmt(kekurangan)}\n'
              'Tabungan saat ini: ${fmt(savings)}\n\n'
              'Saran ambil dari tabungan: ${fmt(ambil)} ($stepInfo).\n'
              'Talangan otomatis sedang mati, jadi tidak ada uang yang dipindah.',
          'Your main balance is not enough for priority items.\n\n'
              'Shortfall: ${fmt(kekurangan)}\n'
              'Savings now: ${fmt(savings)}\n\n'
              'Suggested withdrawal from savings: ${fmt(ambil)} ($stepInfo).\n'
              'Auto cover is off, so no money was moved.',
        ),
      );
    }
    withdrawFromSavings(data, amount: ambil, note: tr('Talangan dari tabungan', 'Covered from savings'));
    return SaldoCheckResult(
      'talangan',
      tr(
        'Saldo utama tidak cukup untuk pos prioritas.\n\n'
            'Kekurangan: ${fmt(kekurangan)}\n'
            'Diambil dari tabungan: ${fmt(ambil)} ($stepInfo)\n'
            'Sisa tabungan: ${fmt(savings - ambil)}\n\n'
            'Bisa dimatikan di Pengaturan → Talangan dari tabungan.',
        'Your main balance is not enough for priority items.\n\n'
            'Shortfall: ${fmt(kekurangan)}\n'
            'Taken from savings: ${fmt(ambil)} ($stepInfo)\n'
            'Savings left: ${fmt(savings - ambil)}\n\n'
            'You can turn this off in Settings → Cover from savings.',
      ),
    );
  }

  return SaldoCheckResult(
    'critical',
    tr(
      'Saldo dan tabungan tidak mencukupi pos prioritas!\n\n'
          'Estimasi kebutuhan prioritas: ${fmt(estPriority)}\n'
          'Saldo: ${fmt(saldo)}\n'
          'Tabungan: ${fmt(savings)}\n\n'
          'Segera cari pemasukan tambahan.',
      'Balance and savings are not enough for priority items!\n\n'
          'Estimated priority needs: ${fmt(estPriority)}\n'
          'Balance: ${fmt(saldo)}\n'
          'Savings: ${fmt(savings)}\n\n'
          'Look for extra income soon.',
    ),
  );
}

/// Nominal talangan yang realistis: kekurangan dibulatkan KE ATAS ke kelipatan
/// [step] (mis. 50.000 atau 100.000, seperti tarik tunai di ATM), tapi tidak
/// lebih dari isi tabungan. [step] 0 = persis sebesar kekurangan.
double talanganAmount(double kekurangan, double savings, double step) {
  if (kekurangan <= 0) return 0;
  if (step <= 0) return math.min(kekurangan, savings);
  final up = (kekurangan / step).ceil() * step;
  if (up <= savings) return up;
  // Tabungan tidak cukup untuk kelipatan berikutnya: ambil kelipatan
  // terbesar yang muat, atau seluruh tabungan kalau itu pun kurang.
  final down = (savings / step).floor() * step;
  return down >= kekurangan ? down : savings;
}

/// Hasil toggleItem: gabungan cek saldo (mode employed) + reminder harga
class ToggleResult {
  final SaldoCheckResult? saldoCheck;
  final String? priceReminder;
  ToggleResult({this.saldoCheck, this.priceReminder});
}

/// Toggle checklist (centang / batal centang satu pos hari ini).
ToggleResult? toggleItem(AppData data, String itemId, bool checked, String mode,
    {double? actualAmount, String? accountId}) {
  final today = todayStr();
  data.dailyLog.putIfAbsent(today, () => {});

  final items = mode == 'unemployed' ? data.unemployed.dailyAllocations : data.employed.operationals;
  AllocItem? item;
  for (final i in items) {
    if (i.id == itemId) {
      item = i;
      break;
    }
  }
  if (item == null) return null;
  final it = item; // non-null lokal, supaya aman dipakai di closure/where()

  final was = data.dailyLog[today]![itemId] ?? false;
  data.dailyLog[today]![itemId] = checked;

  final hist = mode == 'unemployed' ? data.unemployed.history : data.employed.history;

  if (checked && !was) {
    final amt = it.variableAmount ? (actualAmount ?? it.amount) : it.amount;

    addExpense(data,
        amount: amt, note: it.label, itemId: it.id, date: today, mode: mode, accountId: accountId);
    if ((it.freq == 'biweekly' || it.freq == 'interval') && it.biweeklyAnchor == null) {
      it.biweeklyAnchor = today;
    }

    String? reminder;
    if (it.variableAmount) {
      it.recentAmounts.add(amt);
      if (it.recentAmounts.length > 3) it.recentAmounts.removeAt(0);
      if (it.recentAmounts.length == 3) {
        final aboveCount = it.recentAmounts.where((a) => a > it.amount).length;
        if (aboveCount >= 2) {
          final avg = it.recentAmounts.reduce((a, b) => a + b) / it.recentAmounts.length;
          reminder = tr('Pos "${it.label}" 3 kali terakhir sering di atas jatah (${fmt(it.amount)}).\nRata-rata real terakhir: ${fmt(avg)}.\n\nPertimbangkan update jatah default-nya di tab Alokasi.', '"${it.label}" went over its budget (${fmt(it.amount)}) in the last 3 entries.\nRecent actual average: ${fmt(avg)}.\n\nConsider updating its default budget in the Budget tab.');
        }
      }
    }

    final saldoResult = mode == 'employed' ? checkSaldoOperasional(data) : null;
    return ToggleResult(saldoCheck: saldoResult, priceReminder: reminder);
  } else if (!checked && was) {
    final entry = _findEntryForItem(hist, it, today);
    if (entry != null) {
      // deleteEntry sudah sekalian mengembalikan saldo, melepas centang,
      // dan membatalkan catatan tren harga.
      deleteEntry(data, entry.id, mode);
    } else {
      // Tidak ada entri pasangannya (mis. sudah dihapus manual dari Riwayat).
      // Cukup lepas centangnya, saldo tidak perlu disentuh.
      data.dailyLog[today]![itemId] = false;
    }
  }
  return null;
}

/// Total pengeluaran satu pos pada tanggal tertentu.
double spentOnDate(List<HistoryEntry> hist, String itemId, String date) => hist
    .where((h) => h.itemId == itemId && h.date == date && h.type == 'expense')
    .fold<double>(0, (s, h) => s + h.amount);

/// Awal "putaran" yang dihitung untuk pos progres, sesuai frekuensinya:
/// - tiap hari  -> hari ini saja (reset tiap hari)
/// - per periode -> sejak tanggal gajian terakhir (mode Bekerja) atau awal
///   bulan (mode Pengangguran), jadi progres tidak reset di hari berikutnya
/// - selang minggu / setiap N hari -> sejak awal putaran terakhir (kelipatan
///   N dari isian pertama); putaran baru selalu mulai dari 0
String progressWindowStart(AppData data, AllocItem it, String mode) {
  final today = DateTime.now();
  if (it.freq == 'period') {
    if (mode == 'employed') {
      final last = data.employed.lastSalaryDate;
      if (last != null) return last;
    }
    return isoDate(DateTime(today.year, today.month, 1));
  }
  if ((it.freq == 'biweekly' || it.freq == 'interval') && it.biweeklyAnchor != null) {
    final anchor = parseIso(it.biweeklyAnchor!);
    final span = it.freq == 'interval' ? it.intervalDays : it.biweeklyWeeks * 7;
    final diff = today.difference(anchor).inDays;
    if (span > 0 && diff >= 0) {
      return isoDate(anchor.add(Duration(days: (diff ~/ span) * span)));
    }
  }
  return todayStr();
}

/// Total terisi pos progres pada putaran berjalan (lihat [progressWindowStart]).
double spentForItem(AppData data, AllocItem it, String mode) {
  final start = progressWindowStart(data, it, mode);
  final end = todayStr();
  return historyOf(data, mode)
      .where((h) =>
          h.itemId == it.id &&
          h.type == 'expense' &&
          h.date.compareTo(start) >= 0 &&
          h.date.compareTo(end) <= 0)
      .fold<double>(0, (s, h) => s + h.amount);
}

/// Berapa kali jatah sudah terpenuhi penuh di putaran berjalan.
int progressRounds(AppData data, AllocItem it, String mode) {
  if (it.amount <= 0) return 0;
  return (spentForItem(data, it, mode) / it.amount + 1e-9).floor();
}

/// Terisi di "putaran ke-n" yang sedang berjalan (0..jatah). Kalau jatah
/// terpenuhi dan masih ada sisa kali, hitungan mulai lagi dari 0.
double progressInCurrentRound(AppData data, AllocItem it, String mode) {
  final rounds = progressRounds(data, it, mode);
  if (rounds >= it.freqCount) return it.amount;
  return spentForItem(data, it, mode) - rounds * it.amount;
}

/// Semua kali (freqCount) di putaran ini sudah terpenuhi.
bool progressComplete(AppData data, AllocItem it, String mode) =>
    progressRounds(data, it, mode) >= it.freqCount;

/// Berapa kali pos biasa dicentang di putaran berjalan.
int _doneInWindow(AppData data, AllocItem it, String mode) {
  final start = progressWindowStart(data, it, mode);
  final end = todayStr();
  var c = 0;
  data.dailyLog.forEach((date, log) {
    if (date.compareTo(start) >= 0 && date.compareTo(end) <= 0 && log[it.id] == true) c++;
  });
  return c;
}

/// Sisa jatah pos hari ini (pos biasa: penuh kalau belum dicentang).
double remainingToday(AppData data, AllocItem it, String mode) {
  if (it.multiEntry) {
    if (progressComplete(data, it, mode)) return 0.0;
    return math.max(0.0, it.amount - progressInCurrentRound(data, it, mode));
  }
  return data.dailyLog[todayStr()]?[it.id] == true ? 0.0 : it.amount;
}

/// Pos progres dianggap selesai (dailyLog = true) kalau total >= jatah.
void _syncMultiDone(AppData data, AllocItem it, String mode, String date) {
  final done = progressComplete(data, it, mode);
  if (it.freq != 'daily') {
    final start = progressWindowStart(data, it, mode);
    if (date.compareTo(start) < 0) return; // entri dari putaran lama, abaikan
    // satu putaran = satu tanda selesai; bersihkan dulu supaya tidak dobel
    for (final e in data.dailyLog.entries) {
      if (e.key.compareTo(start) >= 0 && e.value.containsKey(it.id)) {
        e.value[it.id] = false;
      }
    }
  }
  data.dailyLog.putIfAbsent(date, () => {})[it.id] = done;
}

/// Catat satu isian pos progres (jumlah + keterangan beli apa).
ToggleResult? addProgressEntry(AppData data, String itemId, String mode,
    {required double amount, String note = '', String? accountId}) {
  final items = mode == 'unemployed'
      ? data.unemployed.dailyAllocations
      : data.employed.operationals;
  AllocItem? it;
  for (final i in items) {
    if (i.id == itemId) it = i;
  }
  if (it == null) return null;
  final today = todayStr();
  addExpense(data,
      amount: amount,
      note: note.isEmpty ? it.label : '${it.label}: $note',
      itemId: it.id,
      date: today,
      mode: mode,
      accountId: accountId);
  if ((it.freq == 'biweekly' || it.freq == 'interval') && it.biweeklyAnchor == null) {
    it.biweeklyAnchor = today;
  }
  _syncMultiDone(data, it, mode, today);
  return ToggleResult(
      saldoCheck: mode == 'employed' ? checkSaldoOperasional(data) : null);
}

/// Cari baris riwayat milik satu pos pada tanggal tertentu.
HistoryEntry? _findEntryForItem(
    List<HistoryEntry> hist, AllocItem it, String date) {
  for (int i = hist.length - 1; i >= 0; i--) {
    final h = hist[i];
    if (h.itemId == it.id && h.date == date && h.type == 'expense') return h;
  }
  for (int i = hist.length - 1; i >= 0; i--) {
    final h = hist[i];
    if (h.itemId == null &&
        h.kind == 'normal' &&
        h.note == it.label &&
        h.date == date &&
        h.type == 'expense') {
      return h;
    }
  }
  return null;
}

/// ─────────────────────────────────────────────────────────────
/// RESET
/// ─────────────────────────────────────────────────────────────
void resetToday(AppData data) {
  final mode = data.mode;
  final items = mode == 'unemployed' ? data.unemployed.dailyAllocations : data.employed.operationals;
  final today = todayStr();
  final log = data.dailyLog[today] ?? {};
  final hist = mode == 'unemployed' ? data.unemployed.history : data.employed.history;

  for (final item in items) {
    if (item.multiEntry) {
      // pos progres: hapus semua isian hari ini
      for (var e = _findEntryForItem(hist, item, today);
          e != null;
          e = _findEntryForItem(hist, item, today)) {
        if (!deleteEntry(data, e.id, mode).ok) break;
      }
    } else if (log[item.id] == true) {
      final entry = _findEntryForItem(hist, item, today);
      if (entry != null) deleteEntry(data, entry.id, mode);
    }
  }
  data.dailyLog[today] = {};
}

void resetSaldoEmployed(AppData data) {
  final d = data.employed;
  for (final a in d.accounts.where((a) => !a.isSavings)) {
    if (a.balance != 0) setBalanceManual(data, 0, accountId: a.id);
  }
}

void resetHistoryEmployed(AppData data) {
  data.employed.history = [];
}

void resetAllUnemployed(AppData data) {
  final d = data.unemployed;
  final today = DateTime.now();
  d.totalBalance = 0;
  d.history = [];
  final firstDay = DateTime(today.year, today.month, 1);
  final lastDay = DateTime(today.year, today.month + 1, 0);
  final allocIds = d.dailyAllocations.map((a) => a.id).toSet();
  DateTime day = firstDay;
  while (!day.isAfter(lastDay)) {
    final ds = isoDate(day);
    final log = data.dailyLog[ds];
    if (log != null) {
      for (final id in allocIds) {
        log.remove(id);
      }
    }
    day = day.add(const Duration(days: 1));
  }
}

void resetAllEmployed(AppData data) {
  final d = data.employed;
  for (final a in d.accounts) {
    a.balance = 0;
  }
  d.history = [];
  d.lastSalaryDate = null;
  data.dailyLog[todayStr()] = {};
}

/// ─────────────────────────────────────────────────────────────
/// RIWAYAT: rekap harian & per periode gaji
/// ─────────────────────────────────────────────────────────────

bool entryCountsInSummary(HistoryEntry e) => e.kind != 'transfer' && e.kind != 'adjust';

class DayGroup {
  final String date;
  final List<HistoryEntry> entries;
  final double income;
  final double expense;
  const DayGroup({
    required this.date,
    required this.entries,
    required this.income,
    required this.expense,
  });
  double get net => income - expense;
}

/// Kelompokkan riwayat per tanggal, urut TERLAMA -> TERBARU.
List<DayGroup> groupByDay(List<HistoryEntry> entries) {
  final byDate = <String, List<HistoryEntry>>{};
  for (final e in entries) {
    byDate.putIfAbsent(e.date, () => []).add(e);
  }
  final dates = byDate.keys.toList()..sort();
  return dates.map((date) {
    final list = byDate[date]!;
    double inc = 0, exp = 0;
    for (final e in list) {
      if (!entryCountsInSummary(e)) continue;
      if (e.type == 'income') {
        inc += e.amount;
      } else {
        exp += e.amount;
      }
    }
    return DayGroup(date: date, entries: list, income: inc, expense: exp);
  }).toList();
}

String fmtTanggalPendek(String iso) {
  final d = parseIso(iso);
  return '${d.day} ${L.monthShort[d.month - 1]}';
}

class SalaryPeriod {
  final String label;
  final String startDate; // inklusif
  final String? endDate; // inklusif, null = masih berjalan (sampai hari ini)
  const SalaryPeriod({required this.label, required this.startDate, this.endDate});
}

/// Daftar periode gaji, 
List<SalaryPeriod> salaryPeriods(EmployedData d) {
  final salaryDates = d.history
      .where((e) => e.kind == 'salary')
      .map((e) => e.date)
      .toSet()
      .toList()
    ..sort();
  if (salaryDates.isEmpty) return [];

  final periods = <SalaryPeriod>[];
  for (int i = 0; i < salaryDates.length; i++) {
    final start = salaryDates[i];
    final end = i + 1 < salaryDates.length
        ? isoDate(parseIso(salaryDates[i + 1]).subtract(const Duration(days: 1)))
        : null;
    final label = end == null
        ? tr('${fmtTanggalPendek(start)} — sekarang', '${fmtTanggalPendek(start)} — now')
        : '${fmtTanggalPendek(start)} – ${fmtTanggalPendek(end)}';
    periods.add(SalaryPeriod(label: label, startDate: start, endDate: end));
  }
  return periods.reversed.toList();
}

List<HistoryEntry> entriesInPeriod(List<HistoryEntry> all, SalaryPeriod p) {
  return all.where((e) {
    if (e.date.compareTo(p.startDate) < 0) return false;
    if (p.endDate != null && e.date.compareTo(p.endDate!) > 0) return false;
    return true;
  }).toList();
}

/// ─────────────────────────────────────────────────────────────
/// POS OTOMATIS, TRANSAKSI SERING, RAPIKAN RIWAYAT
/// ─────────────────────────────────────────────────────────────

/// Catatan yang dibandingkan: huruf kecil, tanpa awalan "Pos: ", spasi rapi.
String normNote(String s) {
  var t = s.toLowerCase().trim();
  final i = t.indexOf(':');
  if (i > 0 && i < 30) t = t.substring(i + 1).trim(); // "jajan: dimsum" -> "dimsum"
  return t.replaceAll(RegExp(r'\s+'), ' ');
}

List<AllocItem> itemsOf(AppData data, String mode) =>
    mode == 'unemployed' ? data.unemployed.dailyAllocations : data.employed.operationals;

/// Tebak pos dari catatan. Urutan:
/// 1. catatan sama persis yang dulu pernah kamu masukkan ke sebuah pos (belajar dari riwayat)
/// 2. catatan menyebut nama pos ("Bensin", "Jajan Hino" -> Jajan)
/// null = tidak ada tebakan (Tanpa pos).
String? guessItemId(AppData data, String note, String mode) {
  final items = itemsOf(data, mode);
  if (items.isEmpty) return null;
  final raw = note.toLowerCase().trim();
  if (raw.isEmpty) return null;
  final ids = {for (final it in items) it.id};

  // 1) awalan "Label:" yang dibuat app untuk pos progres
  for (final it in items) {
    if (raw.startsWith('${it.label.toLowerCase()}:')) return it.id;
  }
  // 2) belajar dari riwayat: catatan yang sama, pos yang masih ada
  final n = normNote(note);
  final hist = historyOf(data, mode);
  for (var i = hist.length - 1; i >= 0; i--) {
    final h = hist[i];
    if (h.type != 'expense' || h.kind != 'normal' || h.itemId == null) continue;
    if (!ids.contains(h.itemId)) continue;
    if (normNote(h.note) == n) return h.itemId;
  }
  // 3) catatan menyebut nama pos (utuh sebagai kata); nama terpanjang menang
  String? best;
  var bestLen = 0;
  for (final it in items) {
    final l = it.label.toLowerCase().trim();
    if (l.isEmpty) continue;
    final re = RegExp('(^|[^a-z0-9])${RegExp.escape(l)}(\$|[^a-z0-9])');
    if (re.hasMatch(raw) && l.length > bestLen) {
      best = it.id;
      bestLen = l.length;
    }
  }
  return best;
}

/// Catat pengeluaran manual, opsional langsung masuk ke sebuah pos.
/// Pos progres (bisa diisi berkali-kali) diperlakukan seperti "+ Catat";
/// pos biasa ikut tercentang hari ini. Jatah yang sudah habis tetap menerima
/// pengeluaran supaya terlihat melebihi jatah, bukan hilang dari alokasi.
ToggleResult? addManualExpense(
  AppData data, {
  required double amount,
  required String note,
  String? itemId,
  String? accountId,
  String? date,
}) {
  final mode = data.mode;
  AllocItem? it;
  if (itemId != null) {
    for (final i in itemsOf(data, mode)) {
      if (i.id == itemId) it = i;
    }
  }
  // tanggal transaksi (notifikasi bisa dikonfirmasi belakangan); default hari ini
  final today = date ?? todayStr();
  if (it == null) {
    addExpense(data, amount: amount, note: note, date: today, accountId: accountId);
  } else {
    final lbl = it.label;
    final clean = note.trim();
    final finalNote = clean.isEmpty || clean.toLowerCase() == lbl.toLowerCase() ||
            clean.toLowerCase().startsWith('${lbl.toLowerCase()}:')
        ? (clean.isEmpty ? lbl : clean)
        : '$lbl: $clean';
    addExpense(data, amount: amount, note: finalNote, itemId: it.id, date: today, mode: mode, accountId: accountId);
    if ((it.freq == 'biweekly' || it.freq == 'interval') && it.biweeklyAnchor == null) {
      it.biweeklyAnchor = today;
    }
    if (it.multiEntry) {
      _syncMultiDone(data, it, mode, today);
    } else {
      data.dailyLog.putIfAbsent(today, () => {})[it.id] = true;
    }
  }
  return ToggleResult(saldoCheck: mode == 'employed' ? checkSaldoOperasional(data) : null);
}

/// Satu tombol cepat: catatan yang sering dipakai + nominal terakhirnya.
class QuickPick {
  final String note;
  final double amount;
  final String? itemId;
  final String? accountId;
  final int count;
  const QuickPick(this.note, this.amount, this.itemId, this.accountId, this.count);
}

/// Catatan pengeluaran yang dipakai minimal [minCount] kali dalam [days] hari
/// terakhir, paling sering dulu. Yang jarang (setahun sekali dsb) tidak masuk.
List<QuickPick> frequentExpenses(AppData data, String mode, {int days = 60, int minCount = 3, int max = 8}) {
  final from = isoDate(DateTime.now().subtract(Duration(days: days)));
  final generic = {'pengeluaran', 'expense', ''};
  final count = <String, int>{};
  final last = <String, HistoryEntry>{};
  final display = <String, String>{};
  for (final h in historyOf(data, mode)) {
    if (h.type != 'expense' || h.kind != 'normal' || h.date.compareTo(from) < 0) continue;
    final n = normNote(h.note);
    if (generic.contains(n)) continue;
    count[n] = (count[n] ?? 0) + 1;
    final prev = last[n];
    if (prev == null || h.date.compareTo(prev.date) >= 0) {
      last[n] = h;
      // tampilkan tanpa awalan "Pos: "
      final raw = h.note.trim();
      final i = raw.indexOf(':');
      display[n] = (i > 0 && i < 30) ? raw.substring(i + 1).trim() : raw;
    }
  }
  final keys = count.keys.where((k) => count[k]! >= minCount).toList()
    ..sort((a, b) => count[b]!.compareTo(count[a]!));
  final ids = {for (final it in itemsOf(data, mode)) it.id};
  return [
    for (final k in keys.take(max))
      QuickPick(
        display[k]!,
        last[k]!.amount,
        (last[k]!.itemId != null && ids.contains(last[k]!.itemId))
            ? last[k]!.itemId
            : guessItemId(data, display[k]!, mode),
        last[k]!.accountId,
        count[k]!,
      ),
  ];
}

/// Usulan "rapikan riwayat": pengeluaran lama tanpa pos (atau posnya sudah
/// dihapus) yang catatannya jelas milik sebuah pos.
List<MapEntry<HistoryEntry, AllocItem>> suggestRelinks(AppData data, String mode) {
  final items = itemsOf(data, mode);
  final byId = {for (final it in items) it.id: it};
  final out = <MapEntry<HistoryEntry, AllocItem>>[];
  for (final h in historyOf(data, mode)) {
    if (h.type != 'expense' || h.kind != 'normal' || h.locked) continue;
    if (h.itemId != null && byId.containsKey(h.itemId)) continue;
    final g = guessItemId(data, h.note, mode);
    if (g != null && byId[g] != null) out.add(MapEntry(h, byId[g]!));
  }
  out.sort((a, b) => b.key.date.compareTo(a.key.date));
  return out;
}

/// Terapkan usulan yang dipilih: tautkan transaksi ke posnya.
/// Saldo tidak berubah (uangnya memang sudah keluar); hanya pengelompokannya.
int applyRelinks(AppData data, String mode, List<MapEntry<HistoryEntry, AllocItem>> picks) {
  final today = todayStr();
  for (final p in picks) {
    p.key.itemId = p.value.id;
  }
  // pos progres: perbarui tanda selesai putaran berjalan
  for (final it in {for (final p in picks) p.value}) {
    if (it.multiEntry) _syncMultiDone(data, it, mode, today);
  }
  return picks.length;
}
