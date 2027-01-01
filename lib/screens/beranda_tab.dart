import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../dialogs.dart';
import 'pending_sheet.dart';
import '../widgets/common.dart';
import '../i18n.dart';

class BerandaTab extends StatelessWidget {
  final AppData data;
  final Future<void> Function() onChanged;
  const BerandaTab({super.key, required this.data, required this.onChanged});

  Future<void> _handleToggle(BuildContext context, AllocItem item, bool checked, String mode) async {
    double? actualAmount;
    String? accountId;
    if (checked && item.variableAmount) {
      final isEmployed = mode == 'employed';
      final res = await showAmountDialog(
        context,
        title: tr('Jumlah Real: ${item.label}', 'Actual Amount: ${item.label}'),
        initialAmount: item.amount.toStringAsFixed(0),
        withNote: false,
        accounts: isEmployed ? data.employed.accounts.where((a) => !a.isSavings).toList() : null,
        memory: isEmployed ? data.employed : null,
        outgoing: true,
        plainBalance: isEmployed ? null : data.unemployed.totalBalance,
      );
      if (res == null) return; // user batal
      actualAmount = res['amount'] as double;
      accountId = res['accountId'] as String?;
    }

    final result = toggleItem(data, item.id, checked, mode, actualAmount: actualAmount, accountId: accountId);
    await onChanged();
    if (!context.mounted) return;
    await _showResult(context, result);
  }

  /// "+ Catat" pos progres: jumlah + keterangan, boleh berkali-kali.
  Future<void> _handleAddProgress(BuildContext context, AllocItem item, String mode) async {
    final res = await showAmountDialog(
      context,
      title: tr('+ Catat: ${item.label}', '+ Log: ${item.label}'),
      noteLabel: tr('Beli apa?', 'Bought what?'),
      accounts: mode == 'employed' ? data.employed.accounts.where((a) => !a.isSavings).toList() : null,
      memory: mode == 'employed' ? data.employed : null,
      outgoing: true,
      plainBalance: mode == 'employed' ? null : data.unemployed.totalBalance,
    );
    if (res == null) return;
    final amt = res['amount'] as double;
    if (amt <= 0) return;
    final result = addProgressEntry(data, item.id, mode,
        amount: amt, note: res['note'] as String, accountId: res['accountId'] as String?);
    await onChanged();
    if (!context.mounted) return;
    await _showResult(context, result);
  }

  /// Satu baris pos di Beranda: checkbox biasa atau progress bar (hilang saat penuh).
  Widget _taskTile(BuildContext context, AllocItem item, Map<String, bool> log, String mode) {
    if (!item.multiEntry) {
      return TaskRowTile(
        item: item,
        checked: log[item.id] == true,
        onToggle: (v) => _handleToggle(context, item, v, mode),
      );
    }
    if (progressComplete(data, item, mode)) return const SizedBox.shrink();
    final spent = progressInCurrentRound(data, item, mode);
    final round = item.freqCount > 1 ? tr('ke-${progressRounds(data, item, mode) + 1} dari ${item.freqCount}', '${progressRounds(data, item, mode) + 1} of ${item.freqCount}') : null;
    return ProgressRowTile(item: item, spent: spent, roundLabel: round, onAdd: () => _handleAddProgress(context, item, mode));
  }

  Future<void> _showResult(BuildContext context, ToggleResult? result) async {
    if (result == null || !context.mounted) return;

    if (result.priceReminder != null) {
      await showInfoDialog(context, title: tr('Cek Jatah Pos', 'Check Item Budget'), message: result.priceReminder!, color: context.colors.tertiary);
    }

    final sc = result.saldoCheck;
    if (sc != null && sc.type != 'none' && context.mounted) {
      final color = sc.type == 'critical'
          ? context.colors.red
          : sc.type == 'talangan'
              ? context.colors.tertiary
              : sc.type == 'shortage'
                  ? context.colors.yellow
                  : context.colors.textMain;
      final titleMap = {
        'limited': tr('Saldo Terbatas', 'Limited Balance'),
        'talangan': tr('Tabungan Digunakan', 'Savings Used'),
        'shortage': tr('Saldo Kurang', 'Balance Short'),
        'critical': tr('Saldo Kritis', 'Critical Balance'),
      };
      await showInfoDialog(context, title: titleMap[sc.type] ?? 'Info', message: sc.message ?? '', color: color);
      if (sc.type == 'talangan') await onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = todayStr();
    final log = data.dailyLog[today] ?? {};
    final mode = data.mode;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PendingBanner(data: data, onChanged: onChanged),
          if (mode == 'unemployed') ..._buildUnemployed(context, log) else ..._buildEmployed(context, log, today),
        ],
      ),
    );
  }

  /// Ke Tabungan / Ambil Tabungan lewat satu dialog yang arahnya bisa ditukar.
  Future<void> _savingsFlow(BuildContext context, {required bool toSavings}) async {
    final d = data.employed;
    final res = await showSavingsDialog(context, d, toSavings: toSavings);
    if (res == null) return;
    final amt = res['amount'] as double;
    final accId = res['accountId'] as String;
    final savId = res['savingsId'] as String;
    if (res['toSavings'] == true) {
      final from = d.accountById(accId);
      if (amt > from.balance) {
        if (context.mounted) {
          await showInfoDialog(context,
              title: tr('Saldo Kurang', 'Balance Short'), message: tr('${from.label} cuma ${fmt(from.balance)}.', '${from.label} only has ${fmt(from.balance)}.'), color: context.colors.red);
        }
        return;
      }
      transferToSavings(data, amount: amt, fromAccountId: accId, toSavingsAccountId: savId);
      await onChanged();
      final result = checkSaldoOperasional(data);
      if (result.type != 'none' && context.mounted) {
        await showInfoDialog(context, title: tr('Info Saldo', 'Balance Info'), message: result.message ?? '');
        await onChanged();
      }
    } else {
      final sav = d.accountById(savId);
      if (amt > sav.balance) {
        if (context.mounted) {
          await showInfoDialog(context,
              title: tr('Tabungan Kurang', 'Savings Short'), message: tr('${sav.label} cuma ${fmt(sav.balance)}.', '${sav.label} only has ${fmt(sav.balance)}.'), color: context.colors.red);
        }
        return;
      }
      withdrawFromSavings(data, amount: amt, toAccountId: accId, fromSavingsAccountId: savId);
      await onChanged();
    }
  }

  /// Keterangan pos di dialog pengeluaran: sisa jatah atau sudah habis.
  String _itemHint(String id, String mode) {
    AllocItem? it;
    for (final i in itemsOf(data, mode)) {
      if (i.id == id) it = i;
    }
    if (it == null) return '';
    if (it.multiEntry) {
      final left = remainingToday(data, it, mode);
      return left > 0
          ? tr('Sisa jatah ${fmt(left)}', '${fmt(left)} left')
          : tr('Jatah habis, tetap dicatat ke pos ini', 'Budget used up, still logged here');
    }
    return data.dailyLog[todayStr()]?[it.id] == true
        ? tr('Sudah dicentang hari ini', 'Already ticked today')
        : tr('Jatah ${fmt(it.amount)}', 'Budget ${fmt(it.amount)}');
  }

  List<Widget> _buildUnemployed(BuildContext context, Map<String, bool> log) {
    final d = data.unemployed;
    double totalAlloc = 0;
    if (d.totalBalance > 0) {
      totalAlloc = d.dailyAllocations
          .where((a) => opActiveTodayUnemployed(data, a))
          .fold(0, (s, a) => s + a.amount);
    }
    // Uang yang benar-benar keluar hari ini (tercatat di riwayat), dibanding jatah.
    final today = todayStr();
    final keluar = d.history
        .where((e) => e.date == today && e.type == 'expense' && entryCountsInSummary(e))
        .fold<double>(0, (s, e) => s + e.amount);
    final cards = [
      StatCard(label: tr('Saldo', 'Balance'), value: fmt(d.totalBalance), color: context.colors.accent),
      StatCard(label: tr('Jatah/Hari', 'Budget/Day'), value: fmt(totalAlloc), color: context.colors.secondary),
      StatCard(
          label: tr('Keluar Hari Ini', 'Spent Today'),
          value: fmt(keluar),
          color: totalAlloc > 0 && keluar > totalAlloc ? context.colors.red : context.colors.secondary),
      if (totalAlloc > 0)
        StatCard(label: tr('Tahan ~', 'Lasts ~'), value: tr('${(d.totalBalance / totalAlloc).floor()} hari', '${(d.totalBalance / totalAlloc).floor()} days'), color: context.colors.tertiary),
    ];

    final activeAllocs = d.dailyAllocations.where((a) => opActiveTodayUnemployed(data, a)).toList();

    return [
      StatGrid(cards),
      SectionTitle(tr('Checklist Hari Ini', 'Today\'s Checklist')),
      if (d.dailyAllocations.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(tr('Belum ada alokasi. Tambah di tab Alokasi.', 'No budget items yet. Add them in the Budget tab.'), style: TextStyle(color: context.colors.textMuted)),
        )
      else if (activeAllocs.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(tr('Tidak ada alokasi untuk hari ini.', 'No budget items for today.'), style: TextStyle(color: context.colors.textMuted)),
        )
      else
        ...activeAllocs.map((a) => _taskTile(context, a, log, 'unemployed')),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ActionButton(
              label: tr('+ Uang Masuk', '+ Money In'),
              color: context.colors.secondaryDark,
              foreground: context.colors.onSecondaryDark,
              onPressed: () async {
                final res = await showAmountDialog(context,
                    title: tr('+ Uang Masuk', '+ Money In'), noteHint: tr('Uang masuk', 'Money in'), plainBalance: d.totalBalance);
                if (res != null) {
                  addIncome(data,
                      amount: res['amount'] as double,
                      note: (res['note'] as String).isEmpty
                          ? tr('Uang masuk', 'Money in')
                          : res['note'] as String);
                  await onChanged();
                }
              }),
          ActionButton(
              label: tr('- Pengeluaran', '- Expense'),
              color: context.colors.tertiaryDark,
              foreground: context.colors.onTertiaryDark,
              onPressed: () async {
                final res = await showAmountDialog(context,
                    title: tr('- Pengeluaran', '- Expense'),
                    noteHint: '',
                    plainBalance: d.totalBalance,
                    outgoing: true,
                    items: itemsOf(data, 'unemployed'),
                    guessItem: (n) => guessItemId(data, n, 'unemployed'),
                    itemHint: (id) => _itemHint(id, 'unemployed'),
                    quick: frequentExpenses(data, 'unemployed'));
                if (res != null) {
                  addManualExpense(data,
                      amount: res['amount'] as double,
                      itemId: res['itemId'] as String?,
                      note: (res['note'] as String).isEmpty
                          ? tr('Pengeluaran', 'Expense')
                          : res['note'] as String);
                  await onChanged();
                }
              }),
          ActionButton(
              label: tr('✎ Set Saldo', '✎ Set Balance'),
              color: context.colors.accentDark,
              foreground: context.colors.onAccentDark,
              onPressed: () async {
                final res = await showAmountDialog(context,
                    title: tr('Set Saldo Manual', 'Set Balance Manually'), initialAmount: d.totalBalance.toStringAsFixed(0), withNote: false);
                if (res != null) {
                  setBalanceManual(data, res['amount'] as double);
                  await onChanged();
                }
              }),
        ],
      ),
    ];
  }

  List<Widget> _buildEmployed(BuildContext context, Map<String, bool> log, String today) {
    final d = data.employed;
    final salary = d.salary;
    final sd = calcSalaryDays(d);
    // Uang bebas per hari sampai gajian, SETELAH semua pos (termasuk yang
    // belum dicentang hari ini) dicadangkan. Negatif = memang kurang.
    final rekap = hitungRekapKebutuhan(data);
    final aman = rekap.cukupSemua;

    final cards = [
      StatCard(label: tr('Saldo', 'Balance'), value: fmt(d.totalBalance), color: context.colors.accent),
      StatCard(label: tr('Tabungan', 'Savings'), value: fmt(d.savingsBalance), color: context.colors.tertiary),
      aman
          ? StatCard(
              label: tr('Bebas/Hari', 'Free/Day'),
              value: fmt(rekap.bebasPerHari),
              color: context.colors.green)
          : StatCard(
              label: tr('Kurang s/d Gajian', 'Short Until Payday'),
              value: fmt(-rekap.sisaBebas),
              color: rekap.cukupPrioritas ? context.colors.yellow : context.colors.red),
      StatCard(label: tr('Gajian lagi', 'Next Payday'), value: tr('${sd.until} hari', '${sd.until} days'), color: context.colors.secondary),
    ];

    final pct = d.salaryPeriodDays > 0 ? (sd.since / d.salaryPeriodDays * 100).clamp(0, 100) : 0.0;
    final progColor = pct < 70 ? context.colors.accent : (pct < 90 ? context.colors.tertiary : context.colors.red);

    final activeOps = visibleOperationalsToday(data);

    return [
      StatGrid(cards),
      AccountBreakdown(accounts: d.accounts.where((a) => !a.isSavings).toList()),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: context.colors.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Periode Gaji (hari ke-${sd.since}/${d.salaryPeriodDays})', 'Pay Period (day ${sd.since}/${d.salaryPeriodDays})'),
                style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: pct / 100,
                minHeight: 8,
                backgroundColor: context.colors.muted,
                valueColor: AlwaysStoppedAnimation(progColor),
              ),
            ),
          ],
        ),
      ),
      if (d.salary > 0 && d.operationals.isNotEmpty)
        RekapKebutuhanCard(rekap: rekap),
      SectionTitle(tr('Operasional Hari Ini', 'Today\'s Spending Items')),
      if (d.operationals.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(tr('Belum ada operasional. Tambah di tab Alokasi.', 'No spending items yet. Add them in the Budget tab.'), style: TextStyle(color: context.colors.textMuted)),
        )
      else if (d.totalBalance <= 0 || salary <= 0)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Text(tr('Input Gaji Dulu!', 'Add Your Salary First!'), style: TextStyle(color: context.colors.tertiary, fontWeight: FontWeight.bold)),
          ),
        )
      else if (activeOps.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(tr('Tidak ada operasional untuk hari ini.', 'No spending items for today.'), style: TextStyle(color: context.colors.textMuted)),
        )
      else
        ...activeOps.map((o) => _taskTile(context, o, log, 'employed')),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.6,
        children: [
          ActionButton(
              label: tr('+ Input Gaji', '+ Add Salary'),
              color: context.colors.secondaryDark,
              foreground: context.colors.onSecondaryDark,
              onPressed: () async {
                final res = await showSalaryDialog(context, d);
                if (res != null) {
                  addSalary(data, res['amount'] as double, accountId: res['accountId'] as String?);
                  await onChanged();
                  final result = checkSaldoOperasional(data);
                  if (result.type != 'none' && context.mounted) {
                    await showInfoDialog(context, title: tr('Info Saldo', 'Balance Info'), message: result.message ?? '');
                    await onChanged();
                  }
                }
              }),
          ActionButton(
              label: tr('+ Pemasukan', '+ Income'),
              color: context.colors.secondaryDark,
              foreground: context.colors.onSecondaryDark,
              onPressed: () async {
                final res = await showAmountDialog(context,
                    title: tr('+ Pemasukan Tambahan', '+ Extra Income'),
                    noteHint: tr('Pemasukan tambahan', 'Extra income'),
                    accounts: d.accounts.where((a) => !a.isSavings).toList(),
                    memory: d);
                if (res != null) {
                  addIncome(data,
                      amount: res['amount'] as double,
                      note: (res['note'] as String).isEmpty
                          ? tr('Pemasukan tambahan', 'Extra income')
                          : res['note'] as String,
                      accountId: res['accountId'] as String?);
                  await onChanged();
                  final result = checkSaldoOperasional(data);
                  if (result.type != 'none' && context.mounted) {
                    await showInfoDialog(context, title: tr('Info Saldo', 'Balance Info'), message: result.message ?? '');
                    await onChanged();
                  }
                }
              }),
          ActionButton(
              label: tr('- Pengeluaran', '- Expense'),
              color: context.colors.tertiaryDark,
              foreground: context.colors.onTertiaryDark,
              onPressed: () async {
                final res = await showAmountDialog(context,
                    title: tr('- Pengeluaran', '- Expense'),
                    noteHint: '',
                    accounts: d.accounts.where((a) => !a.isSavings).toList(),
                    memory: d,
                    outgoing: true,
                    items: itemsOf(data, 'employed'),
                    guessItem: (n) => guessItemId(data, n, 'employed'),
                    itemHint: (id) => _itemHint(id, 'employed'),
                    quick: frequentExpenses(data, 'employed'));
                if (res != null) {
                  final r = addManualExpense(data,
                      amount: res['amount'] as double,
                      itemId: res['itemId'] as String?,
                      note: (res['note'] as String).isEmpty
                          ? tr('Pengeluaran', 'Expense')
                          : res['note'] as String,
                      accountId: res['accountId'] as String?);
                  await onChanged();
                  final result = r?.saldoCheck;
                  if (result != null && result.type != 'none' && context.mounted) {
                    await showInfoDialog(context, title: tr('Info Saldo', 'Balance Info'), message: result.message ?? '');
                    await onChanged();
                  }
                }
              }),
          if (d.accounts.length > 1)
            ActionButton(
                label: tr('\u21c4 Pindah Kantong', '\u21c4 Move Money'),
                color: context.colors.muted,
                foreground: context.colors.onMuted,
                onPressed: () async {
                  final res = await showTransferDialog(context, accounts: d.accounts, memory: d);
                  if (res == null) return;
                  final amt = res['amount'] as double;
                  final from = d.accountById(res['from'] as String);
                  if (amt > from.balance) {
                    if (context.mounted) {
                      await showInfoDialog(context,
                          title: tr('Saldo Kurang', 'Balance Short'),
                          message: tr('${from.label} cuma ${fmt(from.balance)}.', '${from.label} only has ${fmt(from.balance)}.'),
                          color: context.colors.red);
                    }
                    return;
                  }
                  transferBetweenAccounts(data,
                      fromAccountId: res['from'] as String,
                      toAccountId: res['to'] as String,
                      amount: amt,
                      note: (res['note'] as String).isEmpty ? tr('Pindah kantong', 'Wallet transfer') : res['note'] as String);
                  await onChanged();
                }),
          ActionButton(
              label: tr('\u2197 Ke Tabungan', '\u2197 To Savings'),
              color: context.colors.accentDark,
              foreground: context.colors.onAccentDark,
              onPressed: () => _savingsFlow(context, toSavings: true)),
          ActionButton(
              label: tr('\u2199 Ambil Tabungan', '\u2199 From Savings'),
              color: context.colors.muted,
              foreground: context.colors.onMuted,
              onPressed: () => _savingsFlow(context, toSavings: false)),
        ],
      ),
    ];
  }
}

/// Pos progres: bar terpakai/jatah + tombol "+ Catat".
class ProgressRowTile extends StatelessWidget {
  final AllocItem item;
  final double spent;
  final VoidCallback onAdd;
  final String? roundLabel;
  const ProgressRowTile({super.key, required this.item, required this.spent, required this.onAdd, this.roundLabel});

  @override
  Widget build(BuildContext context) {
    final ratio = item.amount > 0 ? (spent / item.amount).clamp(0.0, 1.0) : 0.0;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label, style: TextStyle(fontSize: 13, color: context.colors.textMain)),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: context.colors.muted,
                    valueColor: AlwaysStoppedAnimation(context.colors.accent),
                  ),
                ),
                const SizedBox(height: 3),
                Text(tr('${fmt(spent)} / ${fmt(item.amount)}${roundLabel != null ? '  \u2022  $roundLabel' : ''}', '${fmt(spent)} / ${fmt(item.amount)}${roundLabel != null ? '  \u2022  $roundLabel' : ''}'),
                    style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
              ],
            ),
          ),
          TextButton(onPressed: onAdd, child: Text(tr('+ Catat', '+ Log'))),
        ],
      ),
    );
  }
}
