import 'package:flutter/material.dart';
import '../models.dart';
import '../i18n.dart';
import '../logic.dart';
import '../theme.dart';
import '../dialogs.dart';
import '../widgets/common.dart';
import '../import_export.dart';

/// Satu "jendela" waktu yang bisa dipilih di atas daftar: satu bulan atau satu
/// periode gaji. Tanggal berformat yyyy-MM-dd sehingga bisa dibandingkan sebagai teks.
class _Scope {
  final String label;
  final String start; // inklusif
  final String end; // inklusif
  const _Scope(this.label, this.start, this.end);
}


String _labelBulan(String ym) {
  final y = ym.substring(0, 4);
  final m = int.parse(ym.substring(5, 7));
  return '${L.monthLong[m - 1]} $y';
}

/// "Hari ini", "Kemarin", atau "Sab, 8 Nov" (+ tahun kalau bukan tahun ini).
String _labelHari(String iso) {
  final today = todayStr();
  if (iso == today) return tr('Hari ini', 'Today');
  final yesterday = isoDate(parseIso(today).subtract(const Duration(days: 1)));
  if (iso == yesterday) return tr('Kemarin', 'Yesterday');
  final d = parseIso(iso);
  final base = '${L.dayShort[d.weekday - 1]}, ${fmtTanggalPendek(iso)}';
  return d.year == DateTime.now().year ? base : '$base ${d.year}';
}

class RiwayatTab extends StatefulWidget {
  final AppData data;
  final Future<void> Function() onChanged;

  /// false = tab ini sedang tidak dibuka. Layar tidak membangun apa-apa supaya
  /// tidak ikut dirender setiap kali Beranda menyimpan data.
  final bool active;
  const RiwayatTab({super.key, required this.data, required this.onChanged, this.active = true});

  @override
  State<RiwayatTab> createState() => _RiwayatTabState();
}

class _RiwayatTabState extends State<RiwayatTab> {
  // ── pilihan user ──
  bool _byPeriod = false; // true = periode gaji, false = bulan kalender
  bool _modeInit = false;
  int _scopeIdx = 0; // 0 = terbaru; -1 = Semua Waktu
  String _type = 'all'; // all | expense | income | transfer
  String _accFilter = ''; // id kantong, '' = semua
  String _itemFilter = ''; // id pos, '_none' = tanpa pos, '' = semua
  String _query = '';
  _Scope? _custom; // rentang tanggal bebas dari kalender; menggantikan bulan/periode
  bool _showSummary = false; // false = Daftar, true = Ringkasan
  bool _calendar = false; // true = tampilan Kalender (hanya kalau bukan Ringkasan)
  String? _calMonth; // 'yyyy-MM' bulan yang sedang dibuka di kalender
  String? _calSelected; // tanggal yang diketuk di kalender
  bool _searching = false; // kolom cari terbuka
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();

  // ── hasil hitungan (di-cache; dihitung ulang hanya kalau data / pilihan berubah) ──
  AppData? _cData;
  int _cRevision = -1;
  String _cMode = '';
  String _cKey = '';
  List<_Scope> _monthScopes = const [];
  List<_Scope> _periodScopes = const [];
  List<DayGroup> _daysAsc = const [];
  List<DayGroup> _daysDesc = const [];
  double _totalIncome = 0;
  double _totalExpense = 0;
  int _visibleCount = 0;

  // ringkasan pengeluaran pada rentang + filter yang sedang tampil
  double _expTotal = 0;
  int _expenseDays = 0;
  List<MapEntry<String, double>> _byAccount = const [];
  List<MapEntry<String, double>> _byItem = const [];
  List<HistoryEntry> _top = const [];
  List<HistoryEntry> _expenses = const []; // semua pengeluaran, terbesar dulu

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _hasFilter =>
      _custom != null ||
      _type != 'all' || _accFilter.isNotEmpty || _itemFilter.isNotEmpty || _query.trim().isNotEmpty;

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _setScope(int i) {
    setState(() {
      _scopeIdx = i;
      _custom = null;
    });
    _toTop();
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _searching = false;
      _custom = null;
      _type = 'all';
      _accFilter = '';
      _itemFilter = '';
      _query = '';
    });
    _toTop();
  }

  List<_Scope> get _scopes => _byPeriod ? _periodScopes : _monthScopes;

  void _ensureCache(AppData data, bool isEmployed) {
    final dataChanged = !identical(_cData, data) ||
        _cRevision != data.revision ||
        _cMode != data.mode;

    if (dataChanged) {
      if (_cMode.isNotEmpty && _cMode != data.mode) {
        // ganti mode: filter kantong / pos mode lama tidak berlaku lagi
        _accFilter = '';
        _itemFilter = '';
        _scopeIdx = 0;
        _modeInit = false;
      }
      final all = isEmployed ? data.employed.history : data.unemployed.history;

      _periodScopes = isEmployed
          ? salaryPeriods(data.employed)
              .map((p) => _Scope(p.label, p.startDate, p.endDate ?? '9999-12-31'))
              .toList()
          : const <_Scope>[];

      final months = <String>{todayStr().substring(0, 7)};
      for (final e in all) {
        months.add(e.date.substring(0, 7));
      }
      final sorted = months.toList()..sort((a, b) => b.compareTo(a));
      _monthScopes = sorted.map((ym) => _Scope(_labelBulan(ym), '$ym-01', '$ym-31')).toList();

      // Pertama kali dibuka: mode Bekerja langsung per periode gaji.
      if (!_modeInit) {
        _modeInit = true;
        _byPeriod = _periodScopes.isNotEmpty;
      }
      if (_byPeriod && _periodScopes.isEmpty) _byPeriod = false;
    }

    final scopes = _scopes;
    if (_scopeIdx >= scopes.length) _scopeIdx = 0;

    final key = '$_byPeriod|$_scopeIdx|${_custom?.start}|${_custom?.end}|'
        '$_type|$_accFilter|$_itemFilter|$_query';
    if (!dataChanged && key == _cKey) return;

    final all = isEmployed ? data.employed.history : data.unemployed.history;
    final scope = _custom ?? ((_scopeIdx >= 0 && scopes.isNotEmpty) ? scopes[_scopeIdx] : null);
    final q = _query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    final numericQuery = digits.isNotEmpty && RegExp(r'^[0-9.,\s]+$').hasMatch(q);

    final visible = <HistoryEntry>[];
    for (final e in all) {
      if (scope != null &&
          (e.date.compareTo(scope.start) < 0 || e.date.compareTo(scope.end) > 0)) {
        continue;
      }
      if (_type == 'expense' && !(entryCountsInSummary(e) && e.type == 'expense')) continue;
      if (_type == 'income' && !(entryCountsInSummary(e) && e.type == 'income')) continue;
      if (_type == 'transfer' && e.kind != 'transfer') continue;
      if (_accFilter.isNotEmpty && e.accountId != _accFilter && e.toAccountId != _accFilter) {
        continue;
      }
      if (_itemFilter == '_none') {
        if (e.itemId != null) continue;
      } else if (_itemFilter.isNotEmpty && e.itemId != _itemFilter) {
        continue;
      }
      if (q.isNotEmpty) {
        final hit = e.note.toLowerCase().contains(q) ||
            (numericQuery && e.amount.round().toString().contains(digits));
        if (!hit) continue;
      }
      visible.add(e);
    }

    // rincian pengeluaran (hanya yang dihitung di rekap, bukan pindah/penyesuaian)
    final accSum = <String, double>{};
    final itemSum = <String, double>{};
    final expenses = <HistoryEntry>[];
    final expDates = <String>{};
    double expTotal = 0;
    for (final e in visible) {
      if (!entryCountsInSummary(e) || e.type != 'expense') continue;
      expTotal += e.amount;
      accSum[e.accountId ?? ''] = (accSum[e.accountId ?? ''] ?? 0) + e.amount;
      itemSum[e.itemId ?? ''] = (itemSum[e.itemId ?? ''] ?? 0) + e.amount;
      expenses.add(e);
      expDates.add(e.date);
    }
    int byValueDesc(MapEntry<String, double> a, MapEntry<String, double> b) =>
        b.value.compareTo(a.value);
    _byAccount = accSum.entries.toList()..sort(byValueDesc);
    _byItem = itemSum.entries.toList()..sort(byValueDesc);
    expenses.sort((a, b) => b.amount.compareTo(a.amount));
    _top = expenses.take(5).toList();
    _expenses = expenses;
    _expTotal = expTotal;
    _expenseDays = expDates.length;

    _visibleCount = visible.length;
    _daysAsc = groupByDay(visible);
    _daysDesc = _daysAsc.reversed.toList();
    _totalIncome = _daysAsc.fold(0.0, (s, d) => s + d.income);
    _totalExpense = _daysAsc.fold(0.0, (s, d) => s + d.expense);

    _cData = data;
    _cRevision = data.revision;
    _cMode = data.mode;
    _cKey = key;
  }

  Future<void> _delete(BuildContext context, HistoryEntry e) async {
    final ok = await showConfirmDialog(
      context,
      title: tr('Hapus Transaksi', 'Delete Transaction'),
      message: tr('${e.note}\n${e.type == "income" ? "+" : "-"}${fmt(e.amount)} • ${e.date}\n\nSaldo akan dikembalikan seperti sebelum transaksi ini.', '${e.note}\n${e.type == "income" ? "+" : "-"}${fmt(e.amount)} • ${e.date}\n\nThe balance will be restored to what it was before this transaction.'),
    );
    if (!ok) return;

    final res = deleteEntry(widget.data, e.id);
    if (!res.ok) {
      if (context.mounted) {
        await showInfoDialog(context,
            title: tr('Tidak Bisa Dihapus', 'Can\'t Be Deleted'),
            message: res.reason ?? '',
            color: context.colors.yellow);
      }
      return;
    }
    await widget.onChanged();
  }

  String _accountLabel(String? id) {
    if (id == null) return '-';
    for (final a in widget.data.employed.accounts) {
      if (a.id == id) return a.label;
    }
    return '-';
  }

  String _rangeLabel(String start, String end) {
    if (start == end) return _labelHari(start);
    final thisYear = DateTime.now().year;
    final y = parseIso(end).year;
    final tail = y == thisYear ? '' : ' $y';
    return '${fmtTanggalPendek(start)} – ${fmtTanggalPendek(end)}$tail';
  }

  /// Lompat ke tanggal / rentang tanggal lewat kalender.
  Future<void> _pickRange() async {
    final data = widget.data;
    final all = data.mode == 'employed' ? data.employed.history : data.unemployed.history;
    var earliest = todayStr();
    for (final e in all) {
      if (e.date.compareTo(earliest) < 0) earliest = e.date;
    }
    final now = DateTime.now();
    final last = DateTime(now.year, now.month, now.day);
    var first = parseIso(earliest);
    if (first.isAfter(last)) first = last;
    final cur = _custom;
    final res = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      // hanya dipakai kalau masih di dalam batas (data bisa berubah sejak dipilih)
      initialDateRange: (cur != null &&
              !parseIso(cur.start).isBefore(first) &&
              !parseIso(cur.end).isAfter(last))
          ? DateTimeRange(start: parseIso(cur.start), end: parseIso(cur.end))
          : null,
      helpText: tr('Pilih tanggal atau rentang', 'Pick a date or range'),
      saveText: tr('Pilih', 'Select'),
    );
    if (res == null) return;
    final s = isoDate(res.start);
    final e = isoDate(res.end);
    setState(() => _custom = _Scope(_rangeLabel(s, e), s, e));
    _toTop();
  }

  /// Ekspor transaksi yang sedang tampil (rentang + filter) ke file CSV.
  Future<void> _exportCsv(
      BuildContext context, AppData data, bool isEmployed, bool showAccounts) async {
    final entries = [for (final d in _daysAsc) ...d.entries];
    if (entries.isEmpty) return;
    final items = isEmployed ? data.employed.operationals : data.unemployed.dailyAllocations;
    String itemName(String? id) {
      if (id == null) return '';
      for (final i in items) {
        if (i.id == id) return i.label;
      }
      return '';
    }

    final csv = ImportExport.buildCsv(
      entries,
      accountLabel: (id) => (showAccounts && id != null) ? _accountLabel(id) : '',
      itemLabel: itemName,
    );
    try {
      final path = await ImportExport.exportCsv(csv);
      if (path == null) return; // user batal
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('${entries.length} transaksi diekspor ke CSV', '${entries.length} transactions exported to CSV'))),
      );
    } catch (e) {
      if (!context.mounted) return;
      await showInfoDialog(context,
          title: tr('Gagal Ekspor', 'Export Failed'), message: '$e', color: context.colors.red);
    }
  }

  // ───────────────────────── tampilan Ringkasan ─────────────────────────

  Widget _summaryView(BuildContext context, AppData data, bool isEmployed, bool showAccounts) {
    final c = context.colors;
    final items = isEmployed ? data.employed.operationals : data.unemployed.dailyAllocations;
    String itemName(String id) {
      if (id.isEmpty) return tr('Catatan manual (tanpa pos)', 'Manual entry (no item)');
      for (final i in items) {
        if (i.id == id) return i.label;
      }
      return tr('Pos lain', 'Other item');
    }

    String accName(String id) => id.isEmpty ? tr('Tanpa kantong', 'No wallet') : _accountLabel(id);

    if (_expTotal <= 0) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(tr('Tidak ada pengeluaran pada rentang ini.', 'No spending in this range.'),
            textAlign: TextAlign.center, style: TextStyle(color: c.textMuted)),
      );
    }

    final avg = _expTotal / (_expenseDays > 0 ? _expenseDays : 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardBox(
            context,
            Row(
              children: [
                Expanded(
                  child: Text(tr('Rata-rata keluar per hari', 'Average spent per day'),
                      style: TextStyle(fontSize: 12, color: c.textMuted)),
                ),
                Text(fmt(avg),
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold, color: c.red)),
              ],
            ),
            footnote: tr('dari $_expenseDays hari yang ada pengeluarannya', 'over $_expenseDays days with spending'),
          ),
          if (showAccounts)
            _breakdownCard(
              context,
              tr('Pengeluaran per kantong', 'Spending by wallet'),
              _byAccount,
              accName,
              onTapKey: (k) => _showDrill(context, accKey: k, showAccounts: showAccounts, itemName: itemName, accName: accName),
            ),
          _breakdownCard(
            context,
            tr('Pengeluaran per pos', 'Spending by item'),
            _byItem,
            itemName,
            onTapKey: (k) => _showDrill(context, itemKey: k, showAccounts: showAccounts, itemName: itemName, accName: accName),
          ),
          if (_top.isNotEmpty)
            _cardBox(
              context,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('Pengeluaran terbesar', 'Largest expenses'),
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold, color: c.textMain)),
                  const SizedBox(height: 6),
                  for (final e in _top) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_labelHari(e.date),
                          style: TextStyle(fontSize: 10, color: c.textMuted)),
                    ),
                    HistoryRowTile(
                      flat: true,
                      entry: e,
                      accountLabel: showAccounts ? _accountLabel : null,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Bagian ringkasan tanpa kotak: dipisah garis tipis di bawahnya saja.
  Widget _cardBox(BuildContext context, Widget child, {String? footnote}) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border, width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (footnote != null) ...[
            const SizedBox(height: 2),
            Text(footnote, style: TextStyle(fontSize: 10, color: c.textMuted)),
          ],
        ],
      ),
    );
  }

  Widget _breakdownCard(BuildContext context, String title,
      List<MapEntry<String, double>> rows, String Function(String id) nameOf,
      {void Function(String key)? onTapKey}) {
    final c = context.colors;
    if (rows.isEmpty) return const SizedBox.shrink();
    const maxRows = 8;
    final shown = rows.take(maxRows).toList();
    final restSum = rows.skip(maxRows).fold(0.0, (s, e) => s + e.value);
    final restCount = rows.length - shown.length;

    Widget row(String name, double value, {VoidCallback? onTap}) {
      final double frac =
          _expTotal > 0 ? (value / _expTotal).clamp(0.0, 1.0).toDouble() : 0.0;
      final body = Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textMain)),
                ),
                Text(fmt(value), style: TextStyle(fontSize: 12, color: c.textMain)),
                SizedBox(
                  width: 40,
                  child: Text('${(frac * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11, color: c.textMuted)),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, size: 16, color: c.textMuted),
              ],
            ),
            const SizedBox(height: 3),
            Padding(
              padding: EdgeInsets.only(right: onTap != null ? 16 : 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: frac,
                  minHeight: 5,
                  backgroundColor: c.border,
                  color: c.red,
                ),
              ),
            ),
          ],
        ),
      );
      if (onTap == null) return body;
      return InkWell(borderRadius: BorderRadius.circular(6), onTap: onTap, child: body);
    }

    return _cardBox(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: c.textMain)),
          for (final r in shown)
            row(nameOf(r.key), r.value, onTap: onTapKey == null ? null : () => onTapKey(r.key)),
          if (restCount > 0)
            row(tr('Lainnya ($restCount)', 'Others ($restCount)'), restSum,
                onTap: onTapKey == null
                    ? null
                    : () => _showRest(context, title, rows.skip(maxRows).toList(), nameOf, onTapKey)),
        ],
      ),
    );
  }

  /// Daftar sisa baris "Lainnya" pada kartu rincian; tiap baris bisa diketuk.
  Future<void> _showRest(BuildContext context, String title, List<MapEntry<String, double>> rows,
      String Function(String id) nameOf, void Function(String key) onTapKey) async {
    final key = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final c = ctx.colors;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: c.textMain)),
                const SizedBox(height: 8),
                for (final r in rows)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(nameOf(r.key), style: TextStyle(fontSize: 13, color: c.textMain)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(fmt(r.value), style: TextStyle(fontSize: 13, color: c.textMain)),
                        Icon(Icons.chevron_right, size: 18, color: c.textMuted),
                      ],
                    ),
                    onTap: () => Navigator.pop(ctx, r.key),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (key != null) onTapKey(key);
  }

  /// Rincian satu kantong atau satu pos: isinya diurutkan dari terbesar.
  /// [accKey] / [itemKey]: '' = tanpa kantong / catatan manual tanpa pos.
  Future<void> _showDrill(
    BuildContext context, {
    String? accKey,
    String? itemKey,
    required bool showAccounts,
    required String Function(String id) itemName,
    required String Function(String id) accName,
  }) async {
    bool match(HistoryEntry e) =>
        (accKey == null || (e.accountId ?? '') == accKey) && (itemKey == null || (e.itemId ?? '') == itemKey);
    final list = _expenses.where(match).toList(); // sudah urut terbesar dulu
    if (list.isEmpty) return;
    final total = list.fold<double>(0, (s, e) => s + e.amount);

    // Kantong -> rincian per pos. Pos -> rincian per kantong (kalau ada kantong).
    final groupByItem = itemKey == null;
    final showGroups = groupByItem || (showAccounts && accKey == null);
    final sums = <String, double>{};
    final counts = <String, int>{};
    for (final e in list) {
      final k = groupByItem ? (e.itemId ?? '') : (e.accountId ?? '');
      sums[k] = (sums[k] ?? 0) + e.amount;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final groups = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final title = [
      if (itemKey != null) itemName(itemKey),
      if (accKey != null) accName(accKey),
    ].join('  ·  ');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final c = ctx.colors;
        final share = _expTotal > 0 ? total / _expTotal * 100 : 0.0;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (ctx, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              // ── kepala: nama + total ──
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.textMain)),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmt(total), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.red)),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      tr('${list.length} transaksi • ${share.toStringAsFixed(0)}% dari total',
                          '${list.length} transactions • ${share.toStringAsFixed(0)}% of total'),
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ),
                ],
              ),

              // ── rincian per pos / per kantong ──
              if (showGroups && groups.length > 1) ...[
                const SizedBox(height: 18),
                Text(
                  groupByItem ? tr('PER POS', 'BY ITEM') : tr('PER KANTONG', 'BY WALLET'),
                  style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.bold, color: c.textMuted),
                ),
                for (final g in groups)
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    // ketuk satu pos di dalam kantong -> transaksi pos itu di kantong itu
                    onTap: () {
                      Navigator.pop(ctx);
                      _showDrill(context,
                          accKey: groupByItem ? accKey : g.key,
                          itemKey: groupByItem ? g.key : itemKey,
                          showAccounts: showAccounts,
                          itemName: itemName,
                          accName: accName);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(groupByItem ? itemName(g.key) : accName(g.key),
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, color: c.textMain)),
                              ),
                              Text('${counts[g.key]}×  ', style: TextStyle(fontSize: 11, color: c.textMuted)),
                              Text(fmt(g.value),
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textMain)),
                              Icon(Icons.chevron_right, size: 16, color: c.textMuted),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: total > 0 ? (g.value / total).clamp(0.0, 1.0).toDouble() : 0,
                                minHeight: 4,
                                backgroundColor: c.border,
                                color: c.red,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],

              // ── semua transaksi, terbesar dulu ──
              const SizedBox(height: 18),
              Text(
                tr('SEMUA TRANSAKSI • TERBESAR DULU', 'ALL TRANSACTIONS • LARGEST FIRST'),
                style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.bold, color: c.textMuted),
              ),
              const SizedBox(height: 4),
              for (final e in list) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      _labelHari(e.date),
                      if (itemKey == null) itemName(e.itemId ?? ''),
                      if (showAccounts && accKey == null) accName(e.accountId ?? ''),
                    ].join('  •  '),
                    style: TextStyle(fontSize: 10, color: c.textMuted),
                  ),
                ),
                HistoryRowTile(flat: true, entry: e, accountLabel: null),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickScope() async {
    final canSwitch = widget.data.mode == 'employed' && _periodScopes.isNotEmpty;
    final res = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final scopes = _scopes;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.65),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canSwitch)
                    Row(
                      children: [
                        _underTab(ctx, tr('Periode gaji', 'Pay period'), _byPeriod, () {
                          setState(() {
                            _byPeriod = true;
                            _scopeIdx = 0;
                            _custom = null;
                          });
                          setSheet(() {});
                        }),
                        _underTab(ctx, tr('Bulan', 'Month'), !_byPeriod, () {
                          setState(() {
                            _byPeriod = false;
                            _scopeIdx = 0;
                            _custom = null;
                          });
                          setSheet(() {});
                        }),
                      ],
                    ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        ListTile(
                          title: Text(tr('Semua Waktu', 'All Time')),
                          selected: _scopeIdx == -1 && _custom == null,
                          onTap: () => Navigator.pop(ctx, -1),
                        ),
                        for (int i = 0; i < scopes.length; i++)
                          ListTile(
                            title: Text(scopes[i].label),
                            selected: i == _scopeIdx && _custom == null,
                            onTap: () => Navigator.pop(ctx, i),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (res != null) _setScope(res);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    final data = widget.data;
    final isEmployed = data.mode == 'employed';
    final showAccounts = isEmployed && data.employed.accounts.length > 1;
    _ensureCache(data, isEmployed);

    final scopes = _scopes;
    final scopeLabel = _custom?.label ??
        ((_scopeIdx >= 0 && scopes.isNotEmpty) ? scopes[_scopeIdx].label : tr('Semua Waktu', 'All Time'));
    final c = context.colors;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titleBar(context, data, isEmployed, showAccounts),
        _scopeNav(context, scopes, scopeLabel),
        _activeFilterLine(context, data, isEmployed),
        const SizedBox(height: 4),
        Row(
          children: [
            _underTab(context, tr('Daftar', 'List'), !_showSummary && !_calendar, () {
              setState(() {
                _showSummary = false;
                _calendar = false;
              });
              _toTop();
            }),
            _underTab(context, tr('Kalender', 'Calendar'), !_showSummary && _calendar, () {
              setState(() {
                _showSummary = false;
                _calendar = true;
              });
              _toTop();
            }),
            _underTab(context, tr('Ringkasan', 'Summary'), _showSummary, () {
              setState(() => _showSummary = true);
              _toTop();
            }),
          ],
        ),
        if (_visibleCount == 0)
          _emptyState(context)
        else ...[
          HistorySummaryCard(
              flat: true, title: scopeLabel, income: _totalIncome, expense: _totalExpense),
          if (!_calendar || _showSummary) DailyBarChart(flat: true, days: _daysAsc),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
            child: Row(
              children: [
                Text(tr('$_visibleCount transaksi', '$_visibleCount transactions'),
                    style: TextStyle(fontSize: 11, color: c.textMuted)),
                const Spacer(),
                if (!_showSummary)
                  Text(tr('Geser ke kiri untuk menghapus', 'Swipe left to delete'),
                      style: TextStyle(fontSize: 11, color: c.textMuted)),
              ],
            ),
          ),
        ],
      ],
    );

    // Dibangun malas: hanya bagian yang kelihatan di layar yang dibuat.
    // Header tanggal menempel di atas selama harinya masih digulir. Kalau hari
    // yang ditampilkan sangat banyak (mis. "Semua Waktu" bertahun-tahun), pakai
    // daftar biasa tanpa header menempel supaya tetap ringan.
    final sticky = _daysDesc.length <= 62;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          sliver: SliverToBoxAdapter(child: header),
        ),
        if (_showSummary)
          SliverToBoxAdapter(child: _summaryView(context, data, isEmployed, showAccounts))
        else if (_calendar)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverToBoxAdapter(
              child: _visibleCount == 0 ? const SizedBox.shrink() : _calendarView(context, showAccounts),
            ),
          )
        else if (sticky)
          for (final day in _daysDesc)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _DayHeaderDelegate(
                      height: 30,
                      color: bg,
                      child: _dayHeaderRow(context, day),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) {
                        final entries = day.entries.reversed.toList(); // terbaru dulu
                        return _entryTile(ctx, entries[i], showAccounts);
                      },
                      childCount: day.entries.length,
                    ),
                  ),
                ],
              ),
            )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) => _dayBlock(ctx, _daysDesc[i], showAccounts),
                childCount: _daysDesc.length,
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }

  // ───────────────────────── bagian-bagian layar ─────────────────────────

  /// Baris judul: "Riwayat" + ikon cari / kalender / filter / menu lain.
  /// Saat mencari, baris ini berubah jadi kolom cari.
  Widget _titleBar(BuildContext context, AppData data, bool isEmployed, bool showAccounts) {
    final c = context.colors;
    if (_searching || _query.isNotEmpty) {
      return Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: tr('Cari catatan atau jumlah', 'Search notes or amounts'),
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
              ),
              onChanged: (v) {
                setState(() => _query = v);
                _toTop();
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            tooltip: tr('Tutup pencarian', 'Close search'),
            onPressed: () {
              _searchCtrl.clear();
              setState(() {
                _query = '';
                _searching = false;
              });
              _toTop();
            },
          ),
        ],
      );
    }

    final typeOrItemActive = _type != 'all' || _accFilter.isNotEmpty || _itemFilter.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(tr('Riwayat', 'History'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: c.textMain)),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.search, size: 22),
          tooltip: tr('Cari', 'Search'),
          visualDensity: VisualDensity.compact,
          onPressed: () => setState(() => _searching = true),
        ),
        IconButton(
          icon: Icon(Icons.calendar_month_outlined,
              size: 22, color: _custom != null ? c.accent : null),
          tooltip: tr('Pilih tanggal atau rentang', 'Pick a date or range'),
          visualDensity: VisualDensity.compact,
          onPressed: _pickRange,
        ),
        IconButton(
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.tune, size: 22, color: typeOrItemActive ? c.accent : null),
              if (typeOrItemActive)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          tooltip: tr('Filter', 'Filter'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _openFilterSheet(data, isEmployed, showAccounts),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, size: 22),
          tooltip: tr('Lainnya', 'More'),
          onSelected: (v) {
            if (v == 'csv') _exportCsv(context, data, isEmployed, showAccounts);
            if (v == 'clear') _clearFilters();
          },
          itemBuilder: (_) => [
            PopupMenuItem<String>(
              value: 'csv',
              enabled: _visibleCount > 0,
              child: Text(tr('Ekspor CSV', 'Export CSV')),
            ),
            if (_hasFilter)
              PopupMenuItem<String>(value: 'clear', child: Text(tr('Hapus semua filter', 'Clear all filters'))),
          ],
        ),
      ],
    );
  }

  /// Navigasi rentang: `‹  Oktober 2026 ▾  ›`, tanpa kotak.
  Widget _scopeNav(BuildContext context, List<_Scope> scopes, String label) {
    final c = context.colors;
    final canOlder = _custom == null && _scopeIdx >= 0 && _scopeIdx < scopes.length - 1;
    final canNewer = _custom == null && _scopeIdx > 0;
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: tr('Lebih lama', 'Older'),
          visualDensity: VisualDensity.compact,
          onPressed: canOlder ? () => _setScope(_scopeIdx + 1) : null,
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _pickScope,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold, color: c.textMain)),
                  ),
                  Icon(Icons.arrow_drop_down, size: 20, color: c.textMuted),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: tr('Lebih baru', 'Newer'),
          visualDensity: VisualDensity.compact,
          onPressed: canNewer ? () => _setScope(_scopeIdx - 1) : null,
        ),
      ],
    );
  }

  /// Satu baris teks kecil yang menyebut filter aktif (jenis / kantong / pos).
  Widget _activeFilterLine(BuildContext context, AppData data, bool isEmployed) {
    final c = context.colors;
    final parts = <String>[];
    if (_type == 'expense') parts.add(tr('Keluar', 'Out'));
    if (_type == 'income') parts.add(tr('Masuk', 'In'));
    if (_type == 'transfer') parts.add(tr('Pindah', 'Transfer'));
    if (_accFilter.isNotEmpty) parts.add(_accountLabel(_accFilter));
    if (_itemFilter == '_none') {
      parts.add(tr('Tanpa pos', 'No item'));
    } else if (_itemFilter.isNotEmpty) {
      final items = isEmployed ? data.employed.operationals : data.unemployed.dailyAllocations;
      var name = tr('Pos', 'Item');
      for (final i in items) {
        if (i.id == _itemFilter) name = i.label;
      }
      parts.add(name);
    }
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Icon(Icons.filter_alt_outlined, size: 14, color: c.accent),
          const SizedBox(width: 4),
          Expanded(
            child: Text(parts.join('  •  '),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.accent)),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _type = 'all';
                _accFilter = '';
                _itemFilter = '';
              });
              _toTop();
            },
            style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact, foregroundColor: c.accent),
            child: Text(tr('Hapus', 'Delete'), style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  /// Tab teks bergaris bawah (pengganti chip berkotak).
  Widget _underTab(BuildContext context, String label, bool selected, VoidCallback onTap) {
    final c = context.colors;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? c.accent : c.border,
                width: selected ? 2 : 0.5,
              ),
            ),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? c.accent : c.textMuted)),
        ),
      ),
    );
  }

  /// Lembar filter: jenis, kantong, pos. Berlaku langsung saat dipilih.
  Future<void> _openFilterSheet(AppData data, bool isEmployed, bool showAccounts) async {
    final items = isEmployed ? data.employed.operationals : data.unemployed.dailyAllocations;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final c = ctx.colors;
          void pick(VoidCallback change) {
            setState(change);
            setSheet(() {});
            _toTop();
          }

          Widget section(String title, List<Widget> chips) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 12, color: c.textMuted)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 4, children: chips),
                  ],
                ),
              );

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(tr('Filter', 'Filter'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: c.textMain)),
                          ),
                          TextButton(
                            onPressed: () => pick(() {
                              _type = 'all';
                              _accFilter = '';
                              _itemFilter = '';
                            }),
                            child: Text(tr('Atur ulang', 'Reset')),
                          ),
                        ],
                      ),
                    ),
                    section(tr('Jenis', 'Type'), [
                      for (final t in [
                        ['all', tr('Semua', 'All')],
                        ['expense', tr('Keluar', 'Out')],
                        ['income', tr('Masuk', 'In')],
                        ['transfer', tr('Pindah', 'Transfer')],
                      ])
                        _chip(ctx, t[1], _type == t[0], () => pick(() => _type = t[0]),
                            rightGap: false),
                    ]),
                    if (showAccounts)
                      section(tr('Kantong', 'Wallet'), [
                        _chip(ctx, tr('Semua', 'All'), _accFilter.isEmpty,
                            () => pick(() => _accFilter = ''),
                            rightGap: false),
                        for (final a in data.employed.accounts)
                          _chip(ctx, a.label, _accFilter == a.id,
                              () => pick(() => _accFilter = a.id),
                              rightGap: false),
                      ]),
                    section(tr('Pos', 'Item'), [
                      _chip(ctx, tr('Semua', 'All'), _itemFilter.isEmpty,
                          () => pick(() => _itemFilter = ''),
                          rightGap: false),
                      for (final i in items)
                        _chip(ctx, i.label, _itemFilter == i.id,
                            () => pick(() => _itemFilter = i.id),
                            rightGap: false),
                      _chip(ctx, tr('Tanpa pos', 'No item'), _itemFilter == '_none',
                          () => pick(() => _itemFilter = '_none'),
                          rightGap: false),
                    ]),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(tr('Selesai', 'Done')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
      child: Column(
        children: [
          Text(
            _hasFilter ? tr('Tidak ada transaksi yang cocok', 'No matching transactions') : tr('Belum ada riwayat pada rentang ini', 'No history in this range yet'),
            style: TextStyle(color: c.textMuted),
          ),
          const SizedBox(height: 6),
          if (_hasFilter)
            TextButton(onPressed: _clearFilters, child: Text(tr('Hapus filter', 'Clear filters'))),
          if (_scopeIdx != -1 || _custom != null)
            TextButton(
              onPressed: () => _setScope(-1),
              child: Text(tr('Cari di Semua Waktu', 'Search All Time')),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String label, bool selected, VoidCallback onTap,
      {bool rightGap = true}) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(right: rightGap ? 6 : 0),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: c.accent,
        labelStyle: TextStyle(color: selected ? c.onAccent : c.textMain),
        backgroundColor: c.card,
        side: BorderSide(color: c.border),
      ),
    );
  }

  Widget _dayHeaderRow(BuildContext context, DayGroup day) {
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(_labelHari(day.date),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.textMain)),
        ),
        if (day.income > 0)
          Text('+${fmt(day.income)}  ',
              style: TextStyle(fontSize: 10, color: c.green, fontWeight: FontWeight.w600)),
        if (day.expense > 0)
          Text('-${fmt(day.expense)}',
              style: TextStyle(fontSize: 10, color: c.red, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _entryTile(BuildContext context, HistoryEntry h, bool showAccounts) {
    final c = context.colors;
    return Dismissible(
      key: ValueKey(h.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await _delete(context, h);
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: c.redDark,
        child: Icon(Icons.delete_outline, color: c.onRedDark, size: 20),
      ),
      child: HistoryRowTile(
        flat: true,
        entry: h,
        accountLabel: showAccounts ? _accountLabel : null,
      ),
    );
  }

  /// Nominal singkat untuk sel kalender: 25rb, 1,2jt (atau 25k, 1.2M).
  String _short(double v) {
    if (v >= 1000000) {
      final x = v / 1000000;
      var t = x >= 10 ? x.round().toString() : x.toStringAsFixed(1);
      if (t.endsWith('.0')) t = t.substring(0, t.length - 2);
      if (!L.en) t = t.replaceAll('.', ',');
      return '$t${L.en ? 'M' : 'jt'}';
    }
    if (v >= 1000) return '${(v / 1000).round()}${L.en ? 'k' : 'rb'}';
    return v.round().toString();
  }

  /// Tampilan kalender satu bulan. Ketuk tanggal -> transaksinya tampil di bawah.
  Widget _calendarView(BuildContext context, bool showAccounts) {
    final c = context.colors;
    final byDate = {for (final d in _daysAsc) d.date: d};
    final firstMonth = _daysAsc.first.date.substring(0, 7);
    final lastMonth = _daysAsc.last.date.substring(0, 7);

    // bulan yang dibuka: pilihan user kalau masih dalam rentang, kalau tidak bulan terakhir
    final want = _calMonth;
    final String month =
        (want == null || want.compareTo(firstMonth) < 0 || want.compareTo(lastMonth) > 0) ? lastMonth : want;
    final y = int.parse(month.substring(0, 4));
    final m = int.parse(month.substring(5, 7));
    final first = DateTime(y, m, 1);
    final daysInMonth = DateTime(y, m + 1, 0).day;
    final lead = first.weekday - 1; // Senin = kolom pertama
    String ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
    final prev = ym(DateTime(y, m - 1, 1));
    final next = ym(DateTime(y, m + 1, 1));
    final canPrev = prev.compareTo(firstMonth) >= 0;
    final canNext = next.compareTo(lastMonth) <= 0;

    // tanggal terpilih: pilihan user di bulan ini, kalau tidak hari terakhir yang ada transaksinya
    final picked = _calSelected;
    final inMonth = _daysAsc.where((d) => d.date.startsWith(month)).toList();
    final String? sel = (picked != null && picked.startsWith(month))
        ? picked
        : (inMonth.isEmpty ? null : inMonth.last.date);
    final today = todayStr();

    // total bulan ini (dalam rentang + filter yang aktif)
    double mIn = 0, mOut = 0;
    for (final d in _daysAsc) {
      if (!d.date.startsWith(month)) continue;
      mIn += d.income;
      mOut += d.expense;
    }

    Widget cell(int day) {
      final iso = '$month-${day.toString().padLeft(2, '0')}';
      final g = byDate[iso];
      final isSel = iso == sel;
      final isToday = iso == today;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() {
          _calMonth = month;
          _calSelected = iso;
        }),
        child: Container(
          margin: const EdgeInsets.all(1.5),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: isSel
                ? c.accent.withValues(alpha: 0.18)
                : (g != null && g.expense > 0 ? c.red.withValues(alpha: 0.06) : null),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSel ? c.accent : (isToday ? c.textMuted.withValues(alpha: 0.6) : Colors.transparent),
              width: isSel ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$day',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isToday || isSel ? FontWeight.w800 : FontWeight.w500,
                    color: g == null ? c.textMuted : c.textMain,
                  )),
              const SizedBox(height: 2),
              SizedBox(
                height: 24,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (g != null && g.expense > 0)
                        Text('-${_short(g.expense)}',
                            style: TextStyle(fontSize: 9.5, height: 1.15, color: c.red, fontWeight: FontWeight.w600)),
                      if (g != null && g.income > 0)
                        Text('+${_short(g.income)}',
                            style: TextStyle(fontSize: 9.5, height: 1.15, color: c.green, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= daysInMonth; d++) cell(d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }

    final selGroup = sel == null ? null : byDate[sel];
    final selEntries = selGroup?.entries.reversed.toList() ?? const <HistoryEntry>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── navigasi bulan ──
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: tr('Bulan sebelumnya', 'Previous month'),
              onPressed: canPrev
                  ? () => setState(() {
                        _calMonth = prev;
                        _calSelected = null;
                      })
                  : null,
            ),
            Expanded(
              child: Column(
                children: [
                  Text('${L.monthLong[m - 1]} $y',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: c.textMain)),
                  Text(
                    '${mIn > 0 ? '+${fmt(mIn)}   ' : ''}${mOut > 0 ? '-${fmt(mOut)}' : ''}',
                    style: TextStyle(fontSize: 10.5, color: c.textMuted),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: tr('Bulan berikutnya', 'Next month'),
              onPressed: canNext
                  ? () => setState(() {
                        _calMonth = next;
                        _calSelected = null;
                      })
                  : null,
            ),
          ],
        ),
        // ── nama hari ──
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Text(L.dayShort[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: i == 6 ? c.red.withValues(alpha: 0.8) : c.textMuted)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        // ── kisi tanggal ──
        for (var r = 0; r < cells.length ~/ 7; r++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (var i = 0; i < 7; i++) Expanded(child: cells[r * 7 + i])],
          ),
        const SizedBox(height: 12),
        Divider(height: 1, color: c.border),
        const SizedBox(height: 8),
        // ── transaksi tanggal terpilih ──
        if (sel == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(tr('Tidak ada transaksi di bulan ini.', 'No transactions this month.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: c.textMuted)),
          )
        else if (selGroup == null) ...[
          Text(_labelHari(sel),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c.textMain)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(tr('Tidak ada transaksi di tanggal ini.', 'No transactions on this date.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: c.textMuted)),
          ),
        ] else ...[
          _dayHeaderRow(context, selGroup),
          const SizedBox(height: 3),
          for (final h in selEntries) _entryTile(context, h, showAccounts),
        ],
      ],
    );
  }

  /// Satu hari utuh (header + baris), dipakai untuk daftar tanpa header menempel.
  Widget _dayBlock(BuildContext context, DayGroup day, bool showAccounts) {
    final entries = day.entries.reversed.toList(); // terbaru dulu dalam sehari
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dayHeaderRow(context, day),
          const SizedBox(height: 3),
          ...entries.map((h) => _entryTile(context, h, showAccounts)),
        ],
      ),
    );
  }
}

/// Header tanggal yang menempel (pinned) di atas daftar.
class _DayHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Color color;
  final Widget child;
  _DayHeaderDelegate({required this.height, required this.color, required this.child});

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: color, // harus solid supaya baris di belakangnya tidak tembus
      alignment: Alignment.centerLeft,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _DayHeaderDelegate old) =>
      old.height != height || old.color != color || old.child != child;
}
