import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../i18n.dart';

/// Lembar "Rapikan riwayat": usulan transaksi lama tanpa pos yang jelas
/// milik sebuah pos (dari catatannya). Semua tercentang; hapus centang yang
/// salah, lalu tautkan. Saldo tidak berubah.
Future<void> showRelinkSheet(BuildContext context, AppData data, Future<void> Function() onChanged) async {
  final mode = data.mode;
  final all = suggestRelinks(data, mode);
  if (all.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('Riwayat sudah rapi. Tidak ada transaksi yang perlu ditautkan.',
          'History is already tidy. Nothing to link.')),
    ));
    return;
  }
  final picked = <String>{for (final p in all) p.key.id};

  // kelompok per pos, pos dengan transaksi terbanyak dulu
  final groups = <String, List<MapEntry<HistoryEntry, AllocItem>>>{};
  for (final p in all) {
    groups.putIfAbsent(p.value.id, () => []).add(p);
  }
  final order = groups.keys.toList()..sort((a, b) => groups[b]!.length.compareTo(groups[a]!.length));

  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      final c = ctx.colors;
      final n = picked.length;
      final total = all.where((p) => picked.contains(p.key.id)).fold<double>(0, (s, p) => s + p.key.amount);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('Rapikan riwayat', 'Tidy up history'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.textMain)),
                  const SizedBox(height: 4),
                  Text(
                    tr('Transaksi ini belum masuk pos, tapi catatannya cocok dengan sebuah pos. '
                            'Hapus centang yang salah. Saldo tidak berubah.',
                        'These transactions have no item, but their notes match one. '
                            'Untick any wrong ones. Balances do not change.'),
                    style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.35),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final gid in order) ...[
                    Builder(builder: (_) {
                      final list = groups[gid]!;
                      final allOn = list.every((p) => picked.contains(p.key.id));
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        controlAffinity: ListTileControlAffinity.leading,
                        value: allOn,
                        title: Text('${list.first.value.label}  (${list.length})',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: c.accent)),
                        onChanged: (v) => setS(() {
                          for (final p in list) {
                            if (v == true) {
                              picked.add(p.key.id);
                            } else {
                              picked.remove(p.key.id);
                            }
                          }
                        }),
                      );
                    }),
                    for (final p in groups[gid]!)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.only(left: 32, right: 8),
                        controlAffinity: ListTileControlAffinity.leading,
                        value: picked.contains(p.key.id),
                        title: Text(p.key.note, style: TextStyle(fontSize: 13, color: c.textMain)),
                        subtitle: Text(fmtTanggalPendek(p.key.date),
                            style: TextStyle(fontSize: 11, color: c.textMuted)),
                        secondary: Text(fmt(p.key.amount),
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.red)),
                        onChanged: (v) => setS(() {
                          if (v == true) {
                            picked.add(p.key.id);
                          } else {
                            picked.remove(p.key.id);
                          }
                        }),
                      ),
                    const Divider(height: 8),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.link),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  onPressed: n == 0 ? null : () => Navigator.pop(ctx, true),
                  label: Text(tr('Tautkan $n transaksi (${fmt(total)})', 'Link $n transactions (${fmt(total)})')),
                ),
              ),
            ),
          ],
        ),
      );
    }),
  );
  if (done != true) return;
  final n = applyRelinks(data, mode, all.where((p) => picked.contains(p.key.id)).toList());
  await onChanged();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('$n transaksi sudah masuk posnya.', '$n transactions linked to their items.')),
    ));
  }
}
