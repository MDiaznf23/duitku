import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../dialogs.dart';
import '../widgets/common.dart';
import '../i18n.dart';

class AlokasiTab extends StatelessWidget {
  final AppData data;
  final Future<void> Function() onChanged;
  const AlokasiTab({super.key, required this.data, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final mode = data.mode;
    final items = mode == 'unemployed' ? data.unemployed.dailyAllocations : data.employed.operationals;
    final period = allocPeriodOf(data, mode);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(mode == 'unemployed' ? tr('Kelola Alokasi', 'Manage Budget') : tr('Pos Operasional', 'Spending Items')),
            if (items.isNotEmpty) _TotalSummary(data: data, mode: mode, items: items, period: period),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(tr('Belum ada pos. Tambah lewat tombol di bawah.', 'No items yet. Add one with the button below.'), style: TextStyle(color: context.colors.textMuted)),
              )
            else
              ...items.map((item) => AllocRowTile(
                    item: item,
                    period: period,
                    onEdit: () async {
                      final result = await showAllocFormDialog(context, mode: mode, item: item, period: period);
                      if (result != null) {
                        final idx = items.indexWhere((i) => i.id == item.id);
                        if (idx != -1) items[idx] = result;
                        await onChanged();
                        if (mode == 'employed') {
                          final warn = warnIfOperasionalOverlimit(data);
                          if (warn != null && context.mounted) {
                            await showInfoDialog(context, title: tr('Operasional Melebihi Gaji', 'Spending Items Exceed Salary'), message: warn, color: context.colors.yellow);
                          }
                        }
                      }
                    },
                    onDelete: () async {
                      final ok = await showConfirmDialog(context, title: tr('Hapus', 'Delete'), message: tr('Hapus pos ini?', 'Delete this item?'));
                      if (ok) {
                        items.removeWhere((i) => i.id == item.id);
                        await onChanged();
                      }
                    },
                  )),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.colors.accentDark,
        icon: const Icon(Icons.add),
        label: Text(tr('Tambah Pos', 'Add Item')),
        onPressed: () async {
          final result = await showAllocFormDialog(context, mode: mode, period: period);
          if (result != null) {
            items.add(result);
            await onChanged();
            if (mode == 'employed') {
              final warn = warnIfOperasionalOverlimit(data);
              if (warn != null && context.mounted) {
                await showInfoDialog(context, title: tr('Operasional Melebihi Gaji', 'Spending Items Exceed Salary'), message: warn, color: context.colors.yellow);
              }
            }
          }
        },
      ),
    );
  }
}

/// Ringkasan total semua pos dalam satu periode (atau 30 hari).
class _TotalSummary extends StatelessWidget {
  final AppData data;
  final String mode;
  final List<AllocItem> items;
  final AllocPeriod period;
  const _TotalSummary({required this.data, required this.mode, required this.items, required this.period});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = items.fold<double>(0, (s, it) => s + period.totalOf(it));
    final prio = items.where((it) => it.priority).fold<double>(0, (s, it) => s + period.totalOf(it));
    final nonPrio = total - prio;

    // Mode Bekerja: bandingkan dengan gaji yang bisa dipakai (setelah tabungan).
    double? spendable;
    if (mode == 'employed' && data.employed.salary > 0) {
      spendable = data.employed.salary * (1 - data.employed.savingsPercent / 100);
    }
    final over = spendable != null && total > spendable;
    final sisa = spendable == null ? 0.0 : spendable - total;
    final pct = (spendable == null || spendable <= 0) ? null : (total / spendable * 100);

    final prioColor = c.accent;
    final nonPrioColor = c.secondary;
    final sisaColor = over ? c.red : c.green;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: c.statCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: over ? c.red.withValues(alpha: 0.6) : c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── judul + badge periode ──
          Row(
            children: [
              Text(tr('TOTAL ALOKASI', 'TOTAL BUDGET'),
                  style: TextStyle(
                      fontSize: 10.5, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: c.textMuted)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.textMuted.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  mode == 'employed' ? tr('Periode ${period.days} hari', '${period.days}-day period') : tr('Per 30 hari', 'Per 30 days'),
                  style: TextStyle(fontSize: 10.5, color: c.textMuted, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // ── angka utama ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(fmt(total),
                      style: TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w800, height: 1.1, color: c.textMain)),
                ),
              ),
              if (pct != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 3),
                  child: Text(tr('${pct.toStringAsFixed(0)}% dari gaji', '${pct.toStringAsFixed(0)}% of salary'),
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: over ? c.red : c.textMuted)),
                ),
            ],
          ),
          if (mode == 'unemployed')
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(tr('≈ ${fmt(total / period.days)} per hari', '≈ ${fmt(total / period.days)} per day'),
                  style: TextStyle(fontSize: 12, color: c.textMuted)),
            ),

          // ── bar porsi (hanya kalau ada gaji pembanding) ──
          if (spendable != null) ...[
            const SizedBox(height: 12),
            _PortionBar(
              segments: [
                (prio, prioColor),
                (nonPrio, nonPrioColor),
                if (!over) (sisa, c.textMuted.withValues(alpha: 0.18)),
              ],
              overflow: over,
              overflowColor: c.red,
            ),
          ],

          const SizedBox(height: 12),
          Divider(height: 1, color: c.border),
          const SizedBox(height: 10),

          // ── rincian ──
          if (mode == 'employed') ...[
            _LegendRow(color: prioColor, label: tr('Pos prioritas', 'Priority items'), value: fmt(prio)),
            _LegendRow(color: nonPrioColor, label: tr('Pos lainnya', 'Other items'), value: fmt(nonPrio)),
          ],
          if (spendable != null) ...[
            if (mode == 'employed')
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: c.border.withValues(alpha: 0.6)),
              ),
            _LegendRow(
              color: c.textMuted,
              ring: true,
              label: tr('Gaji bisa dipakai', 'Spendable salary'),
              sub: tr('Setelah dipotong tabungan', 'After savings deduction'),
              value: fmt(spendable),
            ),
            _LegendRow(
              color: over ? c.red : c.green,
              label: over ? tr('Kelebihan alokasi', 'Over budget') : tr('Belum dialokasikan', 'Unallocated'),
              value: '${over ? '−' : ''}${fmt(sisa.abs())}',
              valueColor: sisaColor,
              bold: true,
            ),
          ],
          if (over)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: c.red),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(tr('Total pos melebihi gaji. Kurangi jatah atau frekuensi beberapa pos.', 'Items exceed your salary. Lower some budgets or frequencies.'),
                        style: TextStyle(fontSize: 11.5, color: c.red, height: 1.3)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Bar horizontal bertumpuk, tiap segmen selebar porsinya.
class _PortionBar extends StatelessWidget {
  final List<(double, Color)> segments;
  final bool overflow;
  final Color overflowColor;
  const _PortionBar({required this.segments, required this.overflow, required this.overflowColor});

  @override
  Widget build(BuildContext context) {
    final parts = segments.where((s) => s.$1 > 0).toList();
    final sum = parts.fold<double>(0, (a, s) => a + s.$1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 10,
        decoration: overflow
            ? BoxDecoration(border: Border.all(color: overflowColor, width: 1.2), borderRadius: BorderRadius.circular(6))
            : null,
        child: sum <= 0
            ? const SizedBox.expand()
            : Row(
                children: [
                  for (var i = 0; i < parts.length; i++)
                    Expanded(
                      // flex minimal 1 supaya porsi kecil tetap terlihat
                      flex: (parts[i].$1 / sum * 1000).round().clamp(1, 1000),
                      child: Container(
                        margin: EdgeInsets.only(right: i == parts.length - 1 ? 0 : 2),
                        color: parts[i].$2,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color? color;

  /// true = titik berongga (untuk angka pembanding, bukan bagian dari bar).
  final bool ring;
  final String label;
  final String? sub;
  final String value;
  final Color? valueColor;
  final bool bold;
  const _LegendRow({
    this.color,
    this.ring = false,
    required this.label,
    this.sub,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = color ?? c.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // kolom penanda: selalu 18 px supaya semua label sejajar
          SizedBox(
            width: 18,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ring ? Colors.transparent : dot,
                  border: ring ? Border.all(color: dot, width: 1.5) : null,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(sub!,
                        style: TextStyle(fontSize: 10.5, color: c.textMuted.withValues(alpha: 0.7))),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(value,
              style: TextStyle(
                fontSize: bold ? 14 : 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                color: valueColor ?? c.textMain,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
        ],
      ),
    );
  }
}
