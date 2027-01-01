import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../notif_service.dart';
import '../dialogs.dart' show TransferBoxes;
import '../i18n.dart';

/// Kartu kecil di Beranda: "N transaksi menunggu konfirmasi". Hilang kalau kosong.
class PendingBanner extends StatelessWidget {
  final AppData data;
  final Future<void> Function() onChanged;
  const PendingBanner({super.key, required this.data, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    if (data.pending.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: c.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => showPendingSheet(context, data, onChanged),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.notifications_active_outlined, size: 20, color: c.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(tr('${data.pending.length} transaksi dari notifikasi menunggu konfirmasi', '${data.pending.length} transactions from notifications awaiting confirmation'),
                      style: TextStyle(fontSize: 13, color: c.textMain)),
                ),
                Icon(Icons.chevron_right, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showPendingSheet(
    BuildContext context, AppData data, Future<void> Function() onChanged) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _PendingSheet(data: data, onChanged: onChanged),
  );
}

class _PendingSheet extends StatefulWidget {
  final AppData data;
  final Future<void> Function() onChanged;
  const _PendingSheet({required this.data, required this.onChanged});
  @override
  State<_PendingSheet> createState() => _PendingSheetState();
}

class _PendingSheetState extends State<_PendingSheet> {
  AppData get data => widget.data;

  String? _accLabel(PendingTx p) =>
      data.mode == 'unemployed' ? null : data.employed.accountById(p.accountId).label;

  /// Nama pos tujuan, null kalau tanpa pos / pos sudah dihapus.
  String? _itemLabel(String? id) {
    if (id == null) return null;
    for (final it in itemsOf(data, data.mode)) {
      if (it.id == id) return it.label;
    }
    return null;
  }

  Future<void> _save(PendingTx p) async {
    confirmPending(data, p);
    await widget.onChanged();
    if (mounted) setState(() {});
    if (data.pending.isEmpty && mounted) Navigator.pop(context);
  }

  Future<void> _discard(PendingTx p) async {
    data.pending.removeWhere((x) => x.id == p.id);
    await widget.onChanged();
    if (mounted) setState(() {});
    if (data.pending.isEmpty && mounted) Navigator.pop(context);
  }

  Future<void> _saveAll() async {
    for (final p in List<PendingTx>.from(data.pending)) {
      confirmPending(data, p);
    }
    await widget.onChanged();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _edit(PendingTx p) async {
    final all = data.mode == 'unemployed' ? <Account>[] : data.employed.accounts;
    final spendable = all.where((a) => !a.isSavings).toList();
    String type = p.type;
    String? accId = spendable.any((a) => a.id == p.accountId) ? p.accountId : null;
    if (accId == null && spendable.isNotEmpty) accId = spendable.first.id;
    String? toId;
    for (final a in all) {
      if (a.id != accId) {
        toId = a.id;
        break;
      }
    }
    final amountCtrl = TextEditingController(text: p.amount.round().toString());
    final noteCtrl = TextEditingController(text: p.note);
    final canTransfer = all.length >= 2 && spendable.isNotEmpty;
    final posList = itemsOf(data, data.mode);
    String? itemId = _itemLabel(p.itemId) != null ? p.itemId : null;
    var manualPick = false; // sudah dipilih sendiri: jangan ditimpa tebakan

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final isTransfer = type == 'transfer';
          final sameAcc = isTransfer && accId == toId;

          Widget gap([double h = 14]) => SizedBox(height: h);
          InputDecoration deco(String label) => InputDecoration(
                labelText: label,
                isDense: true,
                labelStyle: const TextStyle(fontSize: 13),
              );
          final c = ctx.colors;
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

          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            title: Text(tr('Dari ${p.sourceLabel}', 'From ${p.sourceLabel}'), style: const TextStyle(fontSize: 17)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'expense', label: Text(tr('Keluar', 'Out'))),
                      ButtonSegment(value: 'income', label: Text(tr('Masuk', 'In'))),
                      if (canTransfer) ButtonSegment(value: 'transfer', label: Text(tr('Pindah', 'Transfer'))),
                    ],
                    selected: {type},
                    onSelectionChanged: (v) => setD(() {
                      type = v.first;
                      if (type != 'transfer' && spendable.isNotEmpty &&
                          !spendable.any((a) => a.id == accId)) {
                        accId = spendable.first.id;
                      }
                      if (type == 'transfer' && accId == toId) {
                        toId = all.firstWhere((a) => a.id != accId, orElse: () => all.first).id;
                      }
                    }),
                  ),
                  gap(),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 15),
                    onChanged: (_) => setD(() {}),
                    decoration: deco(tr('Jumlah (Rp)', 'Amount (Rp)')),
                  ),
                  gap(),
                  TextField(
                    controller: noteCtrl,
                    style: const TextStyle(fontSize: 15),
                    decoration: deco(tr('Catatan', 'Note')),
                    onChanged: (v) {
                      if (type == 'expense' && !manualPick && posList.isNotEmpty) {
                        setD(() => itemId = guessItemId(data, v, data.mode));
                      }
                    },
                  ),
                  if (isTransfer && accId != null && toId != null) ...[
                    gap(),
                    TransferBoxes(
                      fromOptions: all,
                      toOptions: all.where((a) => a.id != accId).toList(),
                      fromId: accId!,
                      toId: toId!,
                      amount: double.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')),
                      onFromChanged: (v) => setD(() {
                        if (v == toId) toId = accId;
                        accId = v;
                      }),
                      onToChanged: (v) => setD(() => toId = v),
                      onSwap: () => setD(() {
                        final t = accId;
                        accId = toId;
                        toId = t;
                      }),
                    ),
                  ] else if (spendable.isNotEmpty) ...[
                    gap(),
                    DropdownButtonFormField<String>(
                      key: ValueKey('acc-$accId'),
                      initialValue: accId,
                      isExpanded: true,
                      decoration: deco(tr('Kantong', 'Wallet')),
                      items: [
                        for (final a in spendable)
                          DropdownMenuItem(value: a.id, child: Text(a.label)),
                      ],
                      onChanged: (v) => setD(() => accId = v),
                    ),
                  ],
                  // ── pos tujuan: hanya untuk pengeluaran ──
                  if (type == 'expense' && posList.isNotEmpty) ...[
                    gap(18),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(tr('MASUK POS', 'ITEM'),
                          style: TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                              color: c.textMuted)),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        chip(tr('Tanpa pos', 'No item'), itemId == null, () => setD(() {
                              itemId = null;
                              manualPick = true;
                            })),
                        for (final it in posList)
                          chip(it.label, itemId == it.id, () => setD(() {
                                itemId = it.id;
                                manualPick = true;
                              })),
                      ],
                    ),
                    if (!manualPick && itemId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(tr('Dipilih otomatis dari catatan', 'Picked from the note'),
                            style: TextStyle(fontSize: 11, color: c.textMuted)),
                      ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Batal', 'Cancel'))),
              FilledButton(
                onPressed: sameAcc ? null : () => Navigator.pop(ctx, true),
                child: Text(tr('Simpan', 'Save')),
              ),
            ],
          );
        },
      ),
    );
    final amtText = amountCtrl.text;
    final noteText = noteCtrl.text;
    amountCtrl.dispose();
    noteCtrl.dispose();
    if (ok != true) return;
    final amt = double.tryParse(amtText.replaceAll(RegExp(r'[^0-9]'), ''));
    if (amt == null || amt <= 0) return;
    confirmPending(data, p,
        type: type,
        amount: amt,
        note: noteText,
        accountId: accId,
        toAccountId: toId,
        itemId: type == 'expense' ? itemId : null,
        keepItem: false);
    await widget.onChanged();
    if (mounted) setState(() {});
    if (data.pending.isEmpty && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = data.pending.reversed.toList(); // terbaru di atas
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(tr('Menunggu konfirmasi', 'Awaiting confirmation'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.textMain)),
                  ),
                  if (items.length > 1) TextButton(onPressed: _saveAll, child: Text(tr('Simpan semua', 'Save all'))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(tr('Ketuk baris untuk mengubah jumlah, catatan, kantong, atau pos.', 'Tap a row to change the amount, note, wallet, or item.'),
                  style: TextStyle(fontSize: 11, color: c.textMuted)),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: items.length,
                itemBuilder: (ctx, i) {
                  final p = items[i];
                  final isOut = p.type == 'expense';
                  final acc = _accLabel(p);
                  final pos = isOut ? _itemLabel(p.itemId) : null;
                  final posLine = isOut ? '\n${tr('Pos', 'Item')}: ${pos ?? tr('Tanpa pos', 'No item')}' : '';
                  return ListTile(
                    onTap: () => _edit(p),
                    leading: Icon(isOut ? Icons.arrow_upward : Icons.arrow_downward,
                        color: isOut ? c.red : c.green),
                    title: Text(p.note.isEmpty ? p.sourceLabel : p.note,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${isOut ? '-' : '+'}${fmt(p.amount)}  •  ${p.sourceLabel}'
                        '${acc != null ? ' → $acc' : ''}  •  ${p.date}$posLine',
                        style: TextStyle(fontSize: 11, color: c.textMuted)),
                    isThreeLine: isOut,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: tr('Buang', 'Discard'),
                          onPressed: () => _discard(p),
                        ),
                        IconButton(
                          icon: Icon(Icons.check, color: c.accent),
                          tooltip: tr('Simpan', 'Save'),
                          onPressed: () => _save(p),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
