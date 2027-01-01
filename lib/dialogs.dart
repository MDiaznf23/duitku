import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'models.dart';
import 'logic.dart';
import 'theme.dart';
import 'i18n.dart';

double? _parseRupiah(String s) {
  final cleaned = s.replaceAll('.', '').replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

/// Format angka sambil diketik: "100000" -> "100.000". 
class RibuanInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Teks kecil keterangan saldo di bawah pilihan kantong. Kalau [outgoing]
/// dan [amount] melebihi [balance], teks berubah merah + selisih kekurangannya.
Widget _balanceHint(BuildContext ctx, String label, double balance,
    {double? amount, bool outgoing = false, double inset = 16}) {
  final short = outgoing && amount != null && amount > balance;
  final name = label.isEmpty ? tr('Saldo', 'Balance') : tr('Saldo $label', '$label balance');
  final text = short
      ? tr('$name: ${fmt(balance)} \u2022 kurang ${fmt(amount - balance)}', '$name: ${fmt(balance)} \u2022 short ${fmt(amount - balance)}')
      : '$name: ${fmt(balance)}';
  return Padding(
    // inset kiri 16 = sejajar dengan isi kolom/dropdown; bawah 6 = jarak ke label berikutnya
    padding: EdgeInsets.fromLTRB(inset, 6, inset, 8),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(text,
          style: TextStyle(
              fontSize: 11, color: short ? ctx.colors.red : ctx.colors.textMuted)),
    ),
  );
}

/// Satu baris info: label di kiri, nilai di kanan (rata kanan).
Widget _infoRow(BuildContext ctx, String label, String value) {
  final style = TextStyle(fontSize: 11, color: ctx.colors.textMuted);
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: style),
      Text(value, style: style.copyWith(fontWeight: FontWeight.w600)),
    ],
  );
}

Future<bool> showConfirmDialog(BuildContext context, {required String title, required String message}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Batal', 'Cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Ya', 'Yes'))),
      ],
    ),
  );
  return res ?? false;
}

Future<void> showInfoDialog(BuildContext context, {required String title, required String message, Color? color}) {
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: TextStyle(color: color ?? context.colors.textMain)),
      content: SingleChildScrollView(child: Text(message)),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}

/// Dialog input jumlah 
Future<Map<String, dynamic>?> showAmountDialog(
  BuildContext context, {
  required String title,
  String? initialAmount,
  bool withNote = true,
  String? noteLabel,
  String noteHint = '',
  List<Account>? accounts,
  String? initialAccountId,
  /// Kalau diisi: pilihan awal kantong diambil dari kantong terakhir dipakai,
  /// dan pilihan baru disimpan ke sini saat user menekan Simpan.
  EmployedData? memory,
  /// true = uang keluar dari kantong terpilih (merah kalau jumlah > saldo).
  bool outgoing = false,
  /// Sumber lain yang juga ditampilkan saldonya (mis. Tabungan di "Ambil
  /// Tabungan"). Merah kalau jumlah > saldonya.
  String? sourceLabel,
  double? sourceBalance,
  /// Mode tanpa kantong (Pengangguran): tampilkan satu saldo saja.
  double? plainBalance,
  /// Pilihan pos (chip). Kalau diisi, hasil dialog memuat 'itemId'.
  List<AllocItem>? items,
  /// Tebak pos dari catatan; dipakai selama user belum memilih sendiri.
  String? Function(String note)? guessItem,
  /// Keterangan singkat pos terpilih (mis. sisa jatah).
  String Function(String itemId)? itemHint,
  /// Tombol cepat transaksi yang sering dicatat.
  List<QuickPick> quick = const [],
}) async {
  final amtCtrl = TextEditingController(text: initialAmount ?? '');
  final noteCtrl = TextEditingController(text: noteHint);
  final showAccountPicker = accounts != null && accounts.length > 1;
  String? selectedAccountId = initialAccountId ??
      (accounts == null || accounts.isEmpty
          ? null
          : (memory != null ? memory.rememberedAccountId(accounts) : accounts.first.id));
  final itemList = items ?? const <AllocItem>[];
  final withItems = itemList.isNotEmpty;
  String? itemId = withItems && guessItem != null ? guessItem(noteHint) : null;
  var manualPick = false; // true setelah user memilih pos sendiri

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final c = ctx.colors;
      // Kolom bergaris tepi: tepi kotak, label bagian, dan chip sejajar di satu garis kiri.
      InputDecoration deco(String label) => InputDecoration(
            labelText: label,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.accent, width: 1.5),
            ),
          );
      Widget section(String t) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(t.toUpperCase(),
                style: TextStyle(
                    fontSize: 10.5, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: c.textMuted)),
          );
      Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            labelStyle: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? c.onAccentDark : c.textMain,
            ),
            selectedColor: c.accentDark,
            side: BorderSide(color: selected ? c.accentDark : c.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onSelected: (_) => onTap(),
          );
      final hintParts = [
        if (withItems && !manualPick && itemId != null) tr('Dipilih otomatis dari catatan', 'Picked from your note'),
        if (withItems && itemId != null && itemHint != null) itemHint(itemId!),
      ];

      return AlertDialog(
        title: Text(title, textAlign: TextAlign.center),
        contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── tombol cepat: transaksi yang sering dicatat ──
                if (quick.isNotEmpty) ...[
                  section(tr('Sering dicatat', 'Frequent')),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final q in quick)
                        ActionChip(
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          side: BorderSide(color: c.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          label: Text.rich(TextSpan(children: [
                            TextSpan(text: q.note, style: TextStyle(fontSize: 12.5, color: c.textMain)),
                            TextSpan(
                                text: '  ${_ribuan(q.amount)}',
                                style: TextStyle(fontSize: 11.5, color: c.textMuted)),
                          ])),
                          onPressed: () => setState(() {
                            amtCtrl.text = _ribuan(q.amount);
                            noteCtrl.text = q.note;
                            if (withItems) {
                              itemId = itemList.any((it) => it.id == q.itemId) ? q.itemId : null;
                              manualPick = true;
                            }
                            if (accounts != null &&
                                q.accountId != null &&
                                accounts.any((a) => a.id == q.accountId)) {
                              selectedAccountId = q.accountId;
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // ── jumlah ──
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RibuanInputFormatter()],
                  autofocus: quick.isEmpty,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  decoration: deco(tr('Jumlah (Rp)', 'Amount (Rp)')),
                ),

                // ── kantong + saldonya ──
                if (showAccountPicker) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('acc-$selectedAccountId'),
                    initialValue: selectedAccountId,
                    isExpanded: true,
                    decoration: deco(tr('Kantong', 'Wallet')),
                    items: accounts
                        .map((a) => DropdownMenuItem(value: a.id, child: Text(a.label)))
                        .toList(),
                    onChanged: (v) => setState(() => selectedAccountId = v),
                  ),
                ],
                if (accounts != null && accounts.isNotEmpty)
                  Builder(builder: (_) {
                    final acc = accounts.firstWhere((a) => a.id == selectedAccountId,
                        orElse: () => accounts.first);
                    return _balanceHint(ctx, acc.label, acc.balance,
                        amount: _parseRupiah(amtCtrl.text), outgoing: outgoing, inset: 12);
                  }),
                if (plainBalance != null)
                  _balanceHint(ctx, '', plainBalance,
                      amount: _parseRupiah(amtCtrl.text), outgoing: outgoing, inset: 12),
                if (sourceLabel != null && sourceBalance != null)
                  _balanceHint(ctx, sourceLabel, sourceBalance,
                      amount: _parseRupiah(amtCtrl.text), outgoing: true, inset: 12),

                // ── catatan ──
                if (withNote) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: noteCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: deco(noteLabel ?? tr('Catatan', 'Note')),
                    onChanged: (v) {
                      if (withItems && !manualPick && guessItem != null) {
                        setState(() => itemId = guessItem(v));
                      }
                    },
                  ),
                ],

                // ── pilih pos: otomatis dari catatan, bisa diganti ──
                if (withItems) ...[
                  const SizedBox(height: 16),
                  section(tr('Masuk pos', 'Item')),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      chip(tr('Tanpa pos', 'No item'), itemId == null, () => setState(() {
                            itemId = null;
                            manualPick = true;
                          })),
                      for (final it in itemList)
                        chip(it.label, itemId == it.id, () => setState(() {
                              itemId = it.id;
                              manualPick = true;
                            })),
                    ],
                  ),
                  if (hintParts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(hintParts.join('  •  '),
                          style: TextStyle(fontSize: 11, color: c.textMuted)),
                    ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final amt = _parseRupiah(amtCtrl.text);
              if (amt == null) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Jumlah tidak valid', 'Invalid amount'), color: ctx.colors.red);
                return;
              }
              if (memory != null && selectedAccountId != null) {
                memory.lastAccountId = selectedAccountId;
              }
              Navigator.pop(ctx, {
                'amount': amt,
                'note': noteCtrl.text.trim(),
                if (accounts != null) 'accountId': selectedAccountId,
                if (withItems) 'itemId': itemId,
              });
            },
            child: Text(tr('Simpan', 'Save')),
          ),
        ],
      );
    }),
  );
}

/// 25000 -> "25.000" (sama dengan format kolom jumlah).
String _ribuan(double v) {
  final n = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write('.');
    b.write(n[i]);
  }
  return b.toString();
}

/// Dialog input gaji dengan info tabungan/bisa-pakai yang update live.
Future<Map<String, dynamic>?> showSalaryDialog(BuildContext context, EmployedData d) async {
  final ctrl = TextEditingController(text: d.salary > 0 ? d.salary.toStringAsFixed(0) : '');
  final nonSavings = d.accounts.where((a) => !a.isSavings).toList();
  String selectedAccountId =
      d.rememberedAccountId(nonSavings) ?? d.defaultAccount.id;
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final amt = _parseRupiah(ctrl.text) ?? 0;
      final sav = amt * d.savingsPercent / 100;
      return AlertDialog(
        title: Text(tr('Input Gaji', 'Add Salary'), textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              inputFormatters: [RibuanInputFormatter()],
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: tr('Jumlah Gaji (Rp)', 'Salary Amount (Rp)')),
            ),
            if (nonSavings.length > 1) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedAccountId,
                decoration: InputDecoration(labelText: tr('Masuk ke kantong', 'Into wallet')),
                items: nonSavings
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.label)))
                    .toList(),
                onChanged: (v) => setState(() => selectedAccountId = v!),
              ),
            ],
            _balanceHint(ctx, d.accountById(selectedAccountId).label,
                d.accountById(selectedAccountId).balance),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _infoRow(ctx, tr('Masuk ke tabungan', 'To savings'), fmt(sav)),
                  const SizedBox(height: 4),
                  _infoRow(ctx, tr('Bisa dipakai', 'Spendable'), fmt(amt - sav)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final v = _parseRupiah(ctrl.text);
              if (v == null) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Jumlah tidak valid', 'Invalid amount'), color: ctx.colors.red);
                return;
              }
              d.lastAccountId = selectedAccountId;
              Navigator.pop(ctx, {'amount': v, 'accountId': selectedAccountId});
            },
            child: Text(tr('Simpan', 'Save')),
          ),
        ],
      );
    }),
  );
}

/// Dua kotak "Keluar dari" dan "Masuk ke" dengan tombol tukar di tengah.
/// Dipakai di semua dialog yang memindah uang antar kantong.
class TransferBoxes extends StatelessWidget {
  final List<Account> fromOptions;
  final List<Account> toOptions;
  final String fromId;
  final String toId;
  final ValueChanged<String> onFromChanged;
  final ValueChanged<String> onToChanged;

  /// null = tombol tukar tidak aktif.
  final VoidCallback? onSwap;

  /// Jumlah yang sedang diketik, untuk menampilkan saldo sesudahnya.
  final double? amount;

  const TransferBoxes({
    super.key,
    required this.fromOptions,
    required this.toOptions,
    required this.fromId,
    required this.toId,
    required this.onFromChanged,
    required this.onToChanged,
    this.onSwap,
    this.amount,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _box(context, outgoing: true, options: fromOptions, selected: fromId, onChanged: onFromChanged),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Divider(color: c.border)),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.swap_vert),
                tooltip: tr('Tukar arah', 'Swap direction'),
                onPressed: onSwap,
              ),
              const SizedBox(width: 8),
              Expanded(child: Divider(color: c.border)),
            ],
          ),
        ),
        _box(context, outgoing: false, options: toOptions, selected: toId, onChanged: onToChanged),
      ],
    );
  }

  Widget _box(
    BuildContext context, {
    required bool outgoing,
    required List<Account> options,
    required String selected,
    required ValueChanged<String> onChanged,
  }) {
    final c = context.colors;
    final acc = options.firstWhere((a) => a.id == selected, orElse: () => options.first);
    final amt = amount ?? 0;
    final after = outgoing ? acc.balance - amt : acc.balance + amt;
    final short = outgoing && amt > acc.balance;
    final color = outgoing ? c.red : c.green;

    final nameStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.textMain);
    final Widget picker = options.length <= 1
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(acc.label, style: nameStyle),
          )
        : DropdownButton<String>(
            value: acc.id,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            style: nameStyle,
            items: [for (final a in options) DropdownMenuItem(value: a.id, child: Text(a.label))],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(outgoing ? Icons.north_east : Icons.south_west, size: 14, color: color),
              const SizedBox(width: 6),
              Text(outgoing ? tr('KELUAR DARI', 'FROM') : tr('MASUK KE', 'TO'),
                  style: TextStyle(
                      fontSize: 10.5, letterSpacing: 0.6, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          picker,
          Text(
            amt > 0
                ? tr('${fmt(acc.balance)}  →  ${fmt(after)}${short ? '  •  kurang ${fmt(amt - acc.balance)}' : ''}', '${fmt(acc.balance)}  →  ${fmt(after)}${short ? '  •  short ${fmt(amt - acc.balance)}' : ''}')
                : tr('Saldo ${fmt(acc.balance)}', 'Balance ${fmt(acc.balance)}'),
            style: TextStyle(fontSize: 11.5, color: short ? c.red : c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Dialog pindah uang antar dua kantong (termasuk ke/dari tabungan).
Future<Map<String, dynamic>?> showTransferDialog(
  BuildContext context, {
  required List<Account> accounts,
  String? title,
  EmployedData? memory,
}) async {
  if (accounts.length < 2) return null;
  final amtCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String fromId = accounts[0].id;
  String toId = accounts[1].id;
  final rf = memory?.lastTransferFromId;
  final rt = memory?.lastTransferToId;
  if (rf != null && accounts.any((a) => a.id == rf)) {
    fromId = rf;
    if (rt != null && rt != rf && accounts.any((a) => a.id == rt)) {
      toId = rt;
    } else {
      toId = accounts.firstWhere((a) => a.id != fromId).id;
    }
  }

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      return AlertDialog(
        title: Text(title ?? tr('Pindah Kantong', 'Move Between Wallets'), textAlign: TextAlign.center),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TransferBoxes(
                  fromOptions: accounts,
                  toOptions: accounts.where((a) => a.id != fromId).toList(),
                  fromId: fromId,
                  toId: toId,
                  amount: _parseRupiah(amtCtrl.text),
                  onFromChanged: (v) => setState(() {
                    if (v == toId) toId = fromId; // pilih tujuan sebagai asal = tukar
                    fromId = v;
                  }),
                  onToChanged: (v) => setState(() => toId = v),
                  onSwap: () => setState(() {
                    final t = fromId;
                    fromId = toId;
                    toId = t;
                  }),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RibuanInputFormatter()],
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: tr('Jumlah (Rp)', 'Amount (Rp)')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(labelText: tr('Catatan (opsional)', 'Note (optional)')),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final amt = _parseRupiah(amtCtrl.text);
              if (amt == null || amt <= 0) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Jumlah tidak valid', 'Invalid amount'), color: ctx.colors.red);
                return;
              }
              if (fromId == toId) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Kantong asal dan tujuan harus beda', 'Source and destination wallets must differ'), color: ctx.colors.red);
                return;
              }
              if (memory != null) {
                memory.lastTransferFromId = fromId;
                memory.lastTransferToId = toId;
              }
              Navigator.pop(ctx, {
                'from': fromId,
                'to': toId,
                'amount': amt,
                'note': noteCtrl.text.trim(),
              });
            },
            child: Text(tr('Pindahkan', 'Move')),
          ),
        ],
      );
    }),
  );
}

/// Dialog ke / ambil tabungan dalam satu tempat. Arahnya bisa ditukar dengan
/// tombol ⇅, jadi tidak perlu keluar dan membuka tombol lain.
///
/// Hasil: {'toSavings': bool, 'amount': double, 'accountId': kantong biasa,
/// 'savingsId': kantong tabungan}.
Future<Map<String, dynamic>?> showSavingsDialog(
  BuildContext context,
  EmployedData d, {
  required bool toSavings,
}) async {
  final spend = d.accounts.where((a) => !a.isSavings).toList();
  final savings = d.accounts.where((a) => a.isSavings).toList();
  if (spend.isEmpty || savings.isEmpty) return null;
  final amtCtrl = TextEditingController();
  String accId = d.rememberedAccountId(spend) ?? spend.first.id;
  String savId = savings.any((a) => a.id == d.defaultSavings.id) ? d.defaultSavings.id : savings.first.id;
  bool dirTo = toSavings;

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      return AlertDialog(
        title: Text(dirTo ? tr('Pindah ke Tabungan', 'Move to Savings') : tr('Ambil dari Tabungan', 'Take from Savings'), textAlign: TextAlign.center),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TransferBoxes(
                  fromOptions: dirTo ? spend : savings,
                  toOptions: dirTo ? savings : spend,
                  fromId: dirTo ? accId : savId,
                  toId: dirTo ? savId : accId,
                  amount: _parseRupiah(amtCtrl.text),
                  onFromChanged: (v) => setState(() {
                    if (dirTo) {
                      accId = v;
                    } else {
                      savId = v;
                    }
                  }),
                  onToChanged: (v) => setState(() {
                    if (dirTo) {
                      savId = v;
                    } else {
                      accId = v;
                    }
                  }),
                  onSwap: () => setState(() => dirTo = !dirTo),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RibuanInputFormatter()],
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: tr('Jumlah (Rp)', 'Amount (Rp)')),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final amt = _parseRupiah(amtCtrl.text);
              if (amt == null || amt <= 0) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Jumlah tidak valid', 'Invalid amount'), color: ctx.colors.red);
                return;
              }
              d.lastAccountId = accId;
              Navigator.pop(ctx, {
                'toSavings': dirTo,
                'amount': amt,
                'accountId': accId,
                'savingsId': savId,
              });
            },
            child: Text(tr('Pindahkan', 'Move')),
          ),
        ],
      );
    }),
  );
}

/// Dialog tambah/edit satu kantong (Tunai, m-Banking, e-Wallet, dst).
Future<Account?> showAccountFormDialog(BuildContext context, {Account? account}) async {
  final isEdit = account != null;
  final nameCtrl = TextEditingController(text: account?.label ?? '');
  String type = account?.type ?? 'cash';
  bool isSavings = account?.isSavings ?? false;

  return showDialog<Account>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      return AlertDialog(
        title: Text(isEdit ? tr('Edit Kantong', 'Edit Wallet') : tr('Tambah Kantong', 'Add Wallet'), textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Nama kantong:', 'Wallet name:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
            TextField(controller: nameCtrl, decoration: InputDecoration(hintText: tr('mis. BCA, GoPay', 'e.g. BCA, GoPay'))),
            const SizedBox(height: 10),
            Text(tr('Jenis:', 'Type:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
            Wrap(
              spacing: 4,
              children: accountTypeLabels.entries
                  .map((e) => ChoiceChip(
                        label: Text(e.value),
                        selected: type == e.key,
                        onSelected: (_) => setState(() => type = e.key),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 4),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr('Ini kantong tabungan', 'This is a savings wallet'), style: TextStyle(fontSize: 12)),
              subtitle: Text(
                  tr('Tidak dihitung sebagai saldo yang bisa dipakai sehari-hari.', 'Not counted as balance for daily spending.'),
                  style: TextStyle(fontSize: 10, color: ctx.colors.textMuted)),
              value: isSavings,
              onChanged: (v) => setState(() => isSavings = v ?? false),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Nama kantong tidak boleh kosong', 'Wallet name cannot be empty'), color: ctx.colors.red);
                return;
              }
              Navigator.pop(
                ctx,
                Account(
                  id: account?.id,
                  label: name,
                  type: type,
                  balance: account?.balance ?? 0,
                  isSavings: isSavings,
                ),
              );
            },
            child: Text(isEdit ? tr('Simpan', 'Save') : tr('Tambah', 'Add')),
          ),
        ],
      );
    }),
  );
}


/// Dialog tambah/edit pos alokasi/operasional — meniru AllocDialog Python
/// (pilihan frekuensi: tiap hari / per periode / selang minggu).
Future<AllocItem?> showAllocFormDialog(
  BuildContext context, {
  required String mode,
  AllocItem? item,

  /// Rentang untuk pratinjau "Total alokasi" (null = tidak ditampilkan).
  AllocPeriod? period,
}) async {
  final isEdit = item != null;
  final nameCtrl = TextEditingController(text: item?.label ?? '');
  final amtCtrl = TextEditingController(text: item != null ? item.amount.toStringAsFixed(0) : '');
  final freqCountCtrl = TextEditingController(text: (item?.freqCount ?? 1).toString());
  final bwWeeksCtrl = TextEditingController(text: (item?.biweeklyWeeks ?? 2).toString());
  final intervalCtrl = TextEditingController(text: (item?.intervalDays ?? 2).toString());

  String freq = item?.freq ?? 'daily';
  final selectedDays = <int>{...(item?.days ?? List.generate(7, (i) => i))};
  final selectedBwDays = <int>{...(item?.biweeklyDays ?? [4])};
  bool priority = item?.priority ?? false;
  bool variableAmount = item?.variableAmount ?? false;
  bool multiEntry = item?.multiEntry ?? false;

  return showDialog<AllocItem>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      AllocItem buildItem(String name, double amt) => AllocItem(
        id: item?.id ?? const Uuid().v4().substring(0, 8),
        label: name,
        amount: amt,
        freq: freq,
        days: freq == 'daily' ? selectedDays.toList() : null,
        freqCount: (freq == 'period' || freq == 'interval')
            ? (int.tryParse(freqCountCtrl.text) ?? 1).clamp(1, 99).toInt()
            : 1,
        intervalDays: freq == 'interval'
            ? (int.tryParse(intervalCtrl.text) ?? 2).clamp(1, 365).toInt()
            : 2,
        biweeklyWeeks: freq == 'biweekly' ? (int.tryParse(bwWeeksCtrl.text) ?? 2) : 2,
        biweeklyDays: freq == 'biweekly' ? selectedBwDays.toList() : [4],
        biweeklyAnchor: (item?.freq == freq) ? item?.biweeklyAnchor : null,
        priority: mode == 'employed' ? priority : false,
        variableAmount: multiEntry ? false : variableAmount,
        multiEntry: multiEntry,
        recentAmounts: item?.recentAmounts,
      );

      /// Kotak pratinjau total alokasi, berubah langsung saat isian diubah.
      Widget totalPreview() {
        final c = ctx.colors;
        final amt = _parseRupiah(amtCtrl.text) ?? 0;
        final p = period!;
        final tmp = buildItem('', amt);
        final n = p.countOf(tmp);
        final total = amt * n;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 12, bottom: 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.accent.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Total alokasi', 'Total budget'), style: TextStyle(fontSize: 11, color: c.textMuted)),
              const SizedBox(height: 2),
              Text('${fmt(total)} ${p.suffix}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.accent)),
              Text(
                amt <= 0
                    ? tr('Isi jumlah untuk melihat total.', 'Enter an amount to see the total.')
                    : tr('$n× × ${fmt(amt)}  •  ${mode == 'employed' ? 'periode gaji ${p.days} hari' : '30 hari'}', '$n× × ${fmt(amt)}  •  ${mode == 'employed' ? '${p.days}-day pay period' : '30 days'}'),
                style: TextStyle(fontSize: 11, color: c.textMuted),
              ),
            ],
          ),
        );
      }

      return AlertDialog(
        title: Text(isEdit ? tr('Edit: ${item.label}', 'Edit: ${item.label}') : tr('Tambah Pos', 'Add Item'), textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Nama pos:', 'Item name:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
              TextField(controller: nameCtrl),
              const SizedBox(height: 10),
              Text(tr('Jumlah (Rp):', 'Amount (Rp):'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [RibuanInputFormatter()],
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Text(tr('Frekuensi:', 'Frequency:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
              Wrap(
                spacing: 4,
                children: [
                  ChoiceChip(
                    label: Text(tr('Tiap hari', 'Every day')),
                    selected: freq == 'daily',
                    onSelected: (_) => setState(() => freq = 'daily'),
                  ),
                  ChoiceChip(
                    label: Text(tr('Per periode', 'Per period')),
                    selected: freq == 'period',
                    onSelected: (_) => setState(() => freq = 'period'),
                  ),
                  ChoiceChip(
                    label: Text(tr('Selang minggu', 'Every few weeks')),
                    selected: freq == 'biweekly',
                    onSelected: (_) => setState(() => freq = 'biweekly'),
                  ),
                  ChoiceChip(
                    label: Text(tr('Setiap N hari', 'Every N days')),
                    selected: freq == 'interval',
                    onSelected: (_) => setState(() => freq = 'interval'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (freq == 'daily') ...[
                Text(tr('Aktif pada hari:', 'Active on:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                Wrap(
                  spacing: 4,
                  children: List.generate(7, (i) {
                    return FilterChip(
                      label: Text(L.dayShort[i]),
                      selected: selectedDays.contains(i),
                      onSelected: (v) => setState(() => v ? selectedDays.add(i) : selectedDays.remove(i)),
                    );
                  }),
                ),
              ],
              if (freq == 'period') ...[
                Text(tr('Berapa kali per periode:', 'Times per period:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                SizedBox(
                  width: 100,
                  child: TextField(controller: freqCountCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
                ),
              ],
              if (freq == 'interval') ...[
                Text(tr('Putaran tiap berapa hari (mis. 7 = seminggu):', 'Cycle length in days (e.g. 7 = weekly):'),
                    style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                SizedBox(
                  width: 100,
                  child: TextField(controller: intervalCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
                ),
                const SizedBox(height: 6),
                Text(tr('Berapa kali per putaran:', 'Times per cycle:'),
                    style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                SizedBox(
                  width: 100,
                  child: TextField(controller: freqCountCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
                ),
              ],
              if (freq == 'biweekly') ...[
                Text(tr('Setiap berapa minggu:', 'Every how many weeks:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                SizedBox(
                  width: 80,
                  child: TextField(controller: bwWeeksCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {})),
                ),
                const SizedBox(height: 6),
                Text(tr('Pada hari:', 'On:'), style: TextStyle(fontSize: 11, color: ctx.colors.textMuted)),
                Wrap(
                  spacing: 4,
                  children: List.generate(7, (i) {
                    return FilterChip(
                      label: Text(L.dayShort[i]),
                      selected: selectedBwDays.contains(i),
                      onSelected: (v) => setState(() => v ? selectedBwDays.add(i) : selectedBwDays.remove(i)),
                    );
                  }),
                ),
              ],
              if (period != null) totalPreview(),
              const SizedBox(height: 4),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(tr('Bisa diisi berkali-kali (mis. jajan)', 'Can be logged many times (e.g. snacks)'),
                    style: TextStyle(fontSize: 12)),
                subtitle: Text(
                    tr('Tampil sebagai progress bar. Tiap catat isi jumlah + keterangan; hilang dari Beranda saat total mencapai jatah.', 'Shown as a progress bar. Each log takes an amount + note; hidden from Home once the total reaches the budget.'),
                    style: TextStyle(fontSize: 10, color: ctx.colors.textMuted)),
                value: multiEntry,
                onChanged: (v) => setState(() => multiEntry = v ?? false),
              ),
              if (!multiEntry)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(tr('Harga pos ini bisa berubah-ubah (mis. kuota, promo)', 'This item\'s price varies (e.g. data plan, promos)'),
                      style: TextStyle(fontSize: 12)),
                  subtitle: Text(
                      tr('Tiap dicentang, kamu akan diminta isi jumlah real saat itu.\nJumlah di atas tetap jadi jatah/acuan default.', 'Each time you tick it, you\'ll enter the actual amount.\nThe amount above stays as the default budget.'),
                      style: TextStyle(fontSize: 10, color: ctx.colors.textMuted)),
                  value: variableAmount,
                  onChanged: (v) => setState(() => variableAmount = v ?? false),
                ),
              if (mode == 'employed') ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(tr('Pos ini prioritas (tidak hilang saat saldo terbatas)', 'Priority item (stays visible when balance is low)'),
                      style: TextStyle(fontSize: 12)),
                  value: priority,
                  onChanged: (v) => setState(() => priority = v ?? false),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Batal', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final amt = _parseRupiah(amtCtrl.text);
              if (name.isEmpty || amt == null) {
                showInfoDialog(ctx, title: tr('Error', 'Error'), message: tr('Data tidak valid', 'Invalid data'), color: ctx.colors.red);
                return;
              }
              final result = buildItem(name, amt);
              Navigator.pop(ctx, result);
            },
            child: Text(isEdit ? tr('Simpan', 'Save') : tr('Tambah', 'Add')),
          ),
        ],
      );
    }),
  );
}
