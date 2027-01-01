import 'package:flutter/material.dart';
import 'dart:io' show Platform;
import '../models.dart';
import '../i18n.dart';
import '../logic.dart';
import '../theme.dart';
import '../dialogs.dart';
import '../widgets/common.dart';
import '../import_export.dart';
import 'notif_settings.dart';
import 'relink_sheet.dart';
import '../notif_service.dart';

class PengaturanTab extends StatelessWidget {
  final AppData data;
  final Future<void> Function() onChanged;
  final Future<void> Function(AppData) onImport;
  final Future<void> Function() onListenerChanged;
  const PengaturanTab({
    super.key,
    required this.data,
    required this.onChanged,
    required this.onImport,
    required this.onListenerChanged,
  });

  Widget _card(BuildContext context, {required Widget child}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: context.colors.border)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final cur = data.mode;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Bahasa / Language'),
          _card(context, child: _languagePicker(context)),
          SectionTitle(tr('Mode Profil', 'Profile Mode')),
          _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Pilih sesuai kondisi kamu sekarang.', 'Choose what fits your situation now.'), style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: cur == 'unemployed' ? context.colors.accent : context.colors.muted,
                          foregroundColor: cur == 'unemployed' ? context.colors.onAccent : context.colors.textMuted,
                        ),
                        onPressed: () async {
                          if (data.mode != 'unemployed') {
                            data.mode = 'unemployed';
                            await onChanged();
                          }
                        },
                        child: Text(tr('Pengangguran', 'Unemployed')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: cur == 'employed' ? context.colors.accent : context.colors.muted,
                          foregroundColor: cur == 'employed' ? context.colors.onAccent : context.colors.textMuted,
                        ),
                        onPressed: () async {
                          if (data.mode != 'employed') {
                            data.mode = 'employed';
                            await onChanged();
                          }
                        },
                        child: Text(tr('Bekerja', 'Employed')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(tr('Aktif sekarang: ${cur == "unemployed" ? "Pengangguran" : "Bekerja"}', 'Active now: ${cur == "unemployed" ? "Unemployed" : "Employed"}'),
                    style: TextStyle(color: context.colors.green, fontSize: 11)),
              ],
            ),
          ),
          if (cur == 'employed') ..._buildSalaryConfig(context),
          if (cur == 'employed') ..._buildAccounts(context),
          SectionTitle(tr('Baca Notifikasi', 'Read Notifications')),
          _card(
            context,
            child: NotifSettings(
              data: data,
              onChanged: onChanged,
              onListenerChanged: onListenerChanged,
            ),
          ),
          SectionTitle(tr('Pengingat & Riwayat', 'Reminder & History')),
          _card(context, child: _reminderAndTidy(context)),
          SectionTitle(tr('Backup & Pindah Data', 'Backup & Move Data')),
          _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Export untuk membawa data (saldo, pos, riwayat) dari HP/komputer ini ke perangkat lain. Import untuk memuat file data.json dari versi desktop atau HP lain — data yang sedang aktif di HP ini akan ditimpa.', 'Export to take your data (balances, items, history) from this phone/computer to another device. Import to load a data.json file from the desktop version or another phone — the data currently on this phone will be replaced.'),
                  style: TextStyle(fontSize: 11, color: context.colors.textMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionButton(
                      label: tr('Export Data', 'Export Data'),
                      color: context.colors.accentDark,
                      foreground: context.colors.onAccentDark,
                      onPressed: () async {
                        try {
                          final path = await ImportExport.exportData(data);
                          if (path == null) return; // user batal
                          if (context.mounted) {
                            final msg = Platform.isAndroid
                                ? tr('Data berhasil disimpan di lokasi yang kamu pilih.', 'Data saved to the location you chose.')
                                : tr('Data tersimpan di:\n$path', 'Data saved to:\n$path');
                            await showInfoDialog(context,
                                title: tr('Berhasil', 'Success'), message: msg, color: context.colors.green);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            await showInfoDialog(context,
                                title: tr('Gagal Export', 'Export Failed'), message: '$e', color: context.colors.red);
                          }
                        }
                      },
                    ),
                    ActionButton(
                      label: tr('Import Data', 'Import Data'),
                      color: context.colors.muted,
                      foreground: context.colors.onMuted,
                      onPressed: () async {
                        try {
                          final imported = await ImportExport.pickAndParseImportFile();
                          if (imported == null) return; // user batal pilih file
                          if (!context.mounted) return;
                          final ok = await showConfirmDialog(
                            context,
                            title: tr('Import Data', 'Import Data'),
                            message:
                                tr('Data yang sedang aktif di HP ini akan DITIMPA dengan isi file yang kamu pilih.\n\nLanjutkan?', 'The data currently on this phone will be REPLACED with the file you choose.\n\nContinue?'),
                          );
                          if (!ok) return;
                          await onImport(imported);
                          if (context.mounted) {
                            await showInfoDialog(context,
                                title: tr('Berhasil', 'Success'),
                                message: tr('Data berhasil diimport.', 'Data imported successfully.'),
                                color: context.colors.green);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            await showInfoDialog(context,
                                title: tr('Gagal Import', 'Import Failed'), message: '$e', color: context.colors.red);
                          }
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          SectionTitle(tr('Reset', 'Reset')),
          _card(
            context,
            child: Builder(
              builder: (context) {
                final resetButtons = <Widget>[
                  ActionButton(
                    label: tr('Reset Hari Ini', 'Reset Today'),
                    color: context.colors.muted,
                    foreground: context.colors.onMuted,
                    onPressed: () async {
                      final ok = await showConfirmDialog(context,
                          title: tr('Reset', 'Reset'), message: tr('Reset checklist hari ini?\nSaldo akan dikembalikan.', 'Reset today\'s checklist?\nBalances will be restored.'));
                      if (ok) {
                        resetToday(data);
                        await onChanged();
                      }
                    },
                  ),
                  if (cur == 'employed') ...[
                    ActionButton(
                      label: tr('Reset Saldo', 'Reset Balance'),
                      color: context.colors.red,
                      foreground: context.colors.onRed,
                      outlined: true,
                      onPressed: () async {
                        final ok = await showConfirmDialog(context,
                            title: tr('Reset Saldo', 'Reset Balance'),
                            message: tr('Reset saldo ke 0?\n\nRiwayat tetap utuh, selisihnya dicatat\nsebagai penyesuaian saldo.', 'Reset balance to 0?\n\nHistory stays intact; the difference is recorded\nas a balance adjustment.'));
                        if (ok) {
                          resetSaldoEmployed(data);
                          await onChanged();
                        }
                      },
                    ),
                    ActionButton(
                      label: tr('Reset Riwayat', 'Reset History'),
                      color: context.colors.muted,
                      foreground: context.colors.onMuted,
                      onPressed: () async {
                        final ok = await showConfirmDialog(context,
                            title: tr('Reset Riwayat', 'Reset History'), message: tr('Hapus semua riwayat transaksi?\nSaldo tidak akan berubah.', 'Delete all transaction history?\nBalances will not change.'));
                        if (ok) {
                          resetHistoryEmployed(data);
                          await onChanged();
                        }
                      },
                    ),
                  ],
                  ActionButton(
                    label: tr('Reset Total', 'Full Reset'),
                    color: context.colors.red,
                    foreground: context.colors.onRed,
                    outlined: true,
                    onPressed: () async {
                      final msg = cur == 'unemployed'
                          ? tr('Reset semua ke awal?\n\n• Saldo → 0\n• Riwayat → bersih\n• Checklist bulan ini → bersih\n\nAksi ini tidak bisa dibatalkan.', 'Reset everything?\n\n• Balance → 0\n• History → cleared\n• This month\'s checklist → cleared\n\nThis cannot be undone.')
                          : tr('Reset semua ke awal?\n\n• Saldo → 0\n• Riwayat → bersih\n• Periode gaji → mulai ulang\n• Checklist hari ini → bersih\n\nAksi ini tidak bisa dibatalkan.', 'Reset everything?\n\n• Balance → 0\n• History → cleared\n• Pay period → restarted\n• Today\'s checklist → cleared\n\nThis cannot be undone.');
                      final ok = await showConfirmDialog(context, title: tr('Reset Total', 'Full Reset'), message: msg);
                      if (ok) {
                        if (cur == 'unemployed') {
                          resetAllUnemployed(data);
                        } else {
                          resetAllEmployed(data);
                        }
                        await onChanged();
                      }
                    },
                  ),
                ];

                // Susun jadi grid 2 kolom yang lebar tiap tombolnya sama,
                final rows = <Widget>[];
                for (var i = 0; i < resetButtons.length; i += 2) {
                  final hasSecond = i + 1 < resetButtons.length;
                  rows.add(
                    Padding(
                      padding: EdgeInsets.only(bottom: i + 2 < resetButtons.length ? 8 : 0),
                      child: Row(
                        children: [
                          Expanded(child: resetButtons[i]),
                          if (hasSecond) ...[
                            const SizedBox(width: 8),
                            Expanded(child: resetButtons[i + 1]),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
              },
            ),
          ),
          SectionTitle(tr('Tentang', 'About')),
          _card(
            context,
            child: Text(tr('DuitKu v2.0 (Flutter) — data disimpan lokal di data.json pada penyimpanan aplikasi.', 'DuitKu v2.0 (Flutter) — data is stored locally in data.json in the app\'s storage.'),
                style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSalaryConfig(BuildContext context) {
    final d = data.employed;
    return [
      SectionTitle(tr('Pengaturan Gaji', 'Salary Settings')),
      _card(
        context,
        child: Column(
          children: [
            _cfgRow(context, tr('Gaji (Rp)', 'Salary (Rp)'), d.salary.toStringAsFixed(0), (v) => d.salary = v, isRupiah: true),
            const SizedBox(height: 8),
            _cfgRow(context, tr('Periode (hari)', 'Period (days)'), d.salaryPeriodDays.toString(), (v) => d.salaryPeriodDays = v.toInt()),
            const SizedBox(height: 8),
            _cfgRow(context, tr('Tabungan (%)', 'Savings (%)'), d.savingsPercent.toStringAsFixed(0), (v) => d.savingsPercent = v),
          ],
        ),
      ),
      SectionTitle(tr('Talangan dari Tabungan', 'Cover from Savings')),
      _card(context, child: _talanganSettings(context)),
    ];
  }

  /// Pengingat harian mencatat pengeluaran + tombol rapikan riwayat lama.
  Widget _reminderAndTidy(BuildContext context) {
    final c = context.colors;
    final mins = data.reminderMinutes;
    final hh = (mins ~/ 60).toString().padLeft(2, '0');
    final mm = (mins % 60).toString().padLeft(2, '0');
    final pending = suggestRelinks(data, data.mode).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Pengingat harian', 'Daily reminder'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          subtitle: Text(
            tr('Notifikasi tiap hari untuk mencatat pengeluaran tunai & belanja yang tidak ada notifikasinya (mis. ShopeePay di Shopee).',
                'A daily notification to log cash spending & purchases that send no notification (e.g. ShopeePay in Shopee).'),
            style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3),
          ),
          value: data.reminderOn,
          onChanged: (v) async {
            data.reminderOn = v;
            if (v) await NotifListener.requestPostNotif();
            await onChanged();
          },
        ),
        if (data.reminderOn)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.schedule),
            title: Text(tr('Jam pengingat', 'Reminder time'), style: const TextStyle(fontSize: 13.5)),
            trailing: Text('$hh:$mm',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c.accent)),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: mins ~/ 60, minute: mins % 60),
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              );
              if (t == null) return;
              data.reminderMinutes = t.hour * 60 + t.minute;
              await onChanged();
            },
          ),
        const Divider(height: 20),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.auto_fix_high),
          title: Text(tr('Rapikan riwayat lama', 'Tidy up old history'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          subtitle: Text(
            pending > 0
                ? tr('$pending transaksi tanpa pos cocok dengan pos yang ada.',
                    '$pending transactions without an item match an existing one.')
                : tr('Semua transaksi yang jelas posnya sudah tertaut.', 'All clearly matching transactions are linked.'),
            style: TextStyle(fontSize: 11.5, color: c.textMuted),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showRelinkSheet(context, data, onChanged),
        ),
      ],
    );
  }

  /// Pilih bahasa tampilan. Langsung berlaku di seluruh app.
  Widget _languagePicker(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'id', label: Text('Indonesia')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {data.lang},
          showSelectedIcon: false,
          onSelectionChanged: (v) async {
            data.lang = v.first;
            L.lang = data.lang;
            await onChanged();
          },
        ),
        const SizedBox(height: 6),
        Text(
          tr('Nama pos & kantong yang kamu buat sendiri tidak ikut diterjemahkan.',
              'Names of items & wallets you created yourself are not translated.'),
          style: TextStyle(fontSize: 11, color: c.textMuted),
        ),
      ],
    );
  }

  /// Saklar talangan otomatis + kelipatan nominal seperti tarik tunai ATM.
  Widget _talanganSettings(BuildContext context) {
    final c = context.colors;
    final d = data.employed;
    const steps = <double>[0, 50000, 100000];
    String stepLabel(double v) => v == 0 ? tr('Pas', 'Exact') : fmt(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Talangan otomatis', 'Auto cover'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          subtitle: Text(
            d.autoTalangan
                ? tr('Kalau saldo utama tidak cukup untuk pos prioritas, kekurangannya langsung diambil dari tabungan.',
                    'When your main balance cannot cover priority items, the shortfall is taken from savings automatically.')
                : tr('Mati. Kamu hanya diberi peringatan dan saran nominal; uang tidak dipindah.',
                    'Off. You only get a warning and a suggested amount; no money is moved.'),
            style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3),
          ),
          value: d.autoTalangan,
          onChanged: (v) async {
            d.autoTalangan = v;
            await onChanged();
          },
        ),
        const SizedBox(height: 8),
        Text(tr('Kelipatan nominal', 'Round to multiples of'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textMain)),
        const SizedBox(height: 6),
        SegmentedButton<double>(
          segments: [for (final v in steps) ButtonSegment(value: v, label: Text(stepLabel(v)))],
          selected: {steps.contains(d.talanganStep) ? d.talanganStep : 50000},
          showSelectedIcon: false,
          onSelectionChanged: (v) async {
            d.talanganStep = v.first;
            await onChanged();
          },
        ),
        const SizedBox(height: 8),
        Text(
          d.talanganStep > 0
              ? tr('Seperti tarik tunai di ATM: kurang ${fmt(32000)} → diambil ${fmt(talanganAmount(32000, 1e12, d.talanganStep))}. '
                      'Kalau tabungan tidak cukup untuk kelipatan berikutnya, diambil sebanyak yang ada.',
                  'Like an ATM withdrawal: short ${fmt(32000)} → takes ${fmt(talanganAmount(32000, 1e12, d.talanganStep))}. '
                      'If savings cannot cover the next multiple, it takes what is there.')
              : tr('Diambil persis sebesar kekurangannya.', 'Takes exactly the shortfall.'),
          style: TextStyle(fontSize: 11, color: c.textMuted, height: 1.35),
        ),
      ],
    );
  }

  List<Widget> _buildAccounts(BuildContext context) {
    final d = data.employed;
    return [
      SectionTitle(tr('Kantong', 'Wallets')),
      _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Pisahkan saldo kamu jadi beberapa kantong (Tunai, m-Banking, e-Wallet, dst). Kantong bertanda "Tabungan" tidak dihitung sebagai saldo yang bisa dipakai sehari-hari.', 'Split your balance into wallets (Cash, m-Banking, e-Wallet, etc). Wallets marked "Savings" are not counted as balance for daily spending.'),
              style: TextStyle(fontSize: 11, color: context.colors.textMuted),
            ),
            const SizedBox(height: 10),
            ...d.accounts.map((a) => AccountRowTile(
                  account: a,
                  onSetBalance: () async {
                    final res = await showAmountDialog(context,
                        title: tr('Set Saldo: ${a.label}', 'Set Balance: ${a.label}'),
                        initialAmount: a.balance.toStringAsFixed(0),
                        withNote: false);
                    if (res != null) {
                      setBalanceManual(data, res['amount'] as double,
                          mode: 'employed', accountId: a.id);
                      await onChanged();
                    }
                  },
                  onEdit: () async {
                    final result = await showAccountFormDialog(context, account: a);
                    if (result != null) {
                      final idx = d.accounts.indexWhere((x) => x.id == a.id);
                      if (idx != -1) {
                        result.balance = a.balance; // saldo tidak diubah lewat form edit
                        d.accounts[idx] = result;
                      }
                      await onChanged();
                    }
                  },
                  onDelete: () async {
                    final sisaJenis = a.isSavings
                        ? d.accounts.where((x) => x.isSavings).length
                        : d.accounts.where((x) => !x.isSavings).length;
                    if (sisaJenis <= 1) {
                      await showInfoDialog(context,
                          title: tr('Tidak Bisa Dihapus', 'Can\'t Be Deleted'),
                          message: a.isSavings
                              ? tr('Minimal harus ada satu kantong tabungan.', 'There must be at least one savings wallet.')
                              : tr('Minimal harus ada satu kantong non-tabungan.', 'There must be at least one non-savings wallet.'),
                          color: context.colors.yellow);
                      return;
                    }
                    if (a.balance != 0) {
                      await showInfoDialog(context,
                          title: tr('Kosongkan Dulu', 'Empty It First'),
                          message:
                              tr('Saldo "${a.label}" masih ${fmt(a.balance)}. Pindahkan dulu ke kantong lain sebelum dihapus.', '"${a.label}" still has ${fmt(a.balance)}. Move it to another wallet before deleting.'),
                          color: context.colors.yellow);
                      return;
                    }
                    final ok = await showConfirmDialog(context,
                        title: tr('Hapus Kantong', 'Delete Wallet'), message: tr('Hapus "${a.label}"?', 'Delete "${a.label}"?'));
                    if (ok) {
                      d.accounts.removeWhere((x) => x.id == a.id);
                      await onChanged();
                    }
                  },
                )),
            const SizedBox(height: 8),
            ActionButton(
              label: tr('+ Tambah Kantong', '+ Add Wallet'),
              color: context.colors.accentDark,
              foreground: context.colors.onAccentDark,
              onPressed: () async {
                final result = await showAccountFormDialog(context);
                if (result != null) {
                  d.accounts.add(result);
                  await onChanged();
                }
              },
            ),
          ],
        ),
      ),
    ];
  }

  Widget _cfgRow(BuildContext context, String label, String value, void Function(double) onSave,
      {bool isRupiah = false}) {
    final ctrl = TextEditingController(text: value);
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 12, color: context.colors.textMuted))),
        Expanded(
          child: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            inputFormatters: isRupiah ? [RibuanInputFormatter()] : null,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 36,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.accentDark,
              foregroundColor: context.colors.onAccentDark,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () async {
              final v = double.tryParse(ctrl.text.replaceAll('.', '').replaceAll(',', ''));
              if (v == null) {
                await showInfoDialog(context, title: tr('Error', 'Error'), message: tr('Nilai tidak valid', 'Invalid value'), color: context.colors.red);
                return;
              }
              onSave(v);
              await onChanged();
              final warn = warnIfOperasionalOverlimit(data);
              if (warn != null && context.mounted) {
                await showInfoDialog(context, title: tr('Operasional Melebihi Gaji', 'Spending Items Exceed Salary'), message: warn, color: context.colors.yellow);
              }
            },
            child: const Text('OK'),
          ),
        ),
      ],
    );
  }
}
