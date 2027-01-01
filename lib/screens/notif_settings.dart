import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../notif_parser.dart';
import '../notif_service.dart';
import 'notif_rule_editor.dart';
import '../i18n.dart';

/// Bagian Pengaturan untuk fitur baca notifikasi pembayaran.
class NotifSettings extends StatefulWidget {
  final AppData data;
  final Future<void> Function() onChanged;

  /// Dipanggil setelah saklar / izin berubah, supaya pendengar dipasang ulang.
  final Future<void> Function() onListenerChanged;
  const NotifSettings({
    super.key,
    required this.data,
    required this.onChanged,
    required this.onListenerChanged,
  });

  @override
  State<NotifSettings> createState() => _NotifSettingsState();
}

class _NotifSettingsState extends State<NotifSettings> with WidgetsBindingObserver {
  bool _granted = false;
  bool _checked = false;
  NotifStatus _st = const NotifStatus();

  AppData get data => widget.data;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // pulang dari layar pengaturan Android
    if (state == AppLifecycleState.resumed) _checkPermission();
  }

  Future<void> _checkPermission() async {
    final g = await NotifListener.hasPermission();
    if (!mounted) return;
    setState(() {
      _granted = g;
      _checked = true;
    });
    await widget.onListenerChanged();
    await _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    // beri waktu layanan native menyala / tersambung
    await Future.delayed(const Duration(milliseconds: 600));
    final st = await NotifListener.status();
    if (mounted) setState(() => _st = st);
  }

  Future<void> _save() async {
    await widget.onChanged();
    // daftar aplikasi / saklarnya mungkin berubah -> kabari layanan native
    await NotifListener.syncSources(data);
    if (mounted) setState(() {});
  }

  Future<void> _toggle(bool v) async {
    data.notifEnabled = v;
    if (v) ensureDefaultSources(data);
    await widget.onChanged();
    if (v) await NotifListener.requestPostNotif();
    if (v && !await NotifListener.hasPermission()) {
      await NotifListener.requestPermission();
    }
    await _checkPermission();
  }

  // ── aksi ────────────────────────────────────────────────────

  Future<void> _addSource({String pkg = '', String label = ''}) async {
    final pkgCtrl = TextEditingController(text: pkg);
    final labelCtrl = TextEditingController(text: label);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Tambah aplikasi', 'Add app')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              autofocus: label.isEmpty,
              decoration: InputDecoration(labelText: tr('Nama', 'Name'), hintText: tr('mis. DANA', 'e.g. DANA')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pkgCtrl,
              decoration: InputDecoration(
                labelText: tr('Nama paket', 'Package name'),
                hintText: tr('mis. id.dana', 'e.g. id.dana'),
                helperText: tr('Lihat di Info aplikasi, atau ketuk dari daftar\n"Aplikasi lain yang terdeteksi".', 'See App info, or tap one from\n"Other detected apps".'),
                helperMaxLines: 2,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Batal', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Tambah', 'Add'))),
        ],
      ),
    );
    final p = pkgCtrl.text.trim();
    final l = labelCtrl.text.trim();
    pkgCtrl.dispose();
    labelCtrl.dispose();
    if (ok != true || p.isEmpty) return;
    if (data.notifSources.any((s) => s.pkg == p)) return;
    data.notifSources.add(NotifSource(pkg: p, label: l.isEmpty ? p : l));
    data.unknownPkgs.remove(p);
    await _save();
  }

  /// Uji cepat teks notifikasi dengan aturan umum (tanpa aturan khusus).
  Future<void> _tryParser() async {
    final textCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final c = ctx.colors;
          final r = textCtrl.text.trim().isEmpty ? null : parseNotification(title: '', text: textCtrl.text);
          return AlertDialog(
            title: Text(tr('Coba teks notifikasi', 'Test notification text')),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: textCtrl,
                    autofocus: true,
                    minLines: 3,
                    maxLines: 6,
                    onChanged: (_) => setD(() {}),
                    decoration: InputDecoration(
                      hintText: tr('Tempel judul + isi notifikasi', 'Paste the notification title + text'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: textCtrl.text.trim().isEmpty
                          ? c.muted
                          : r == null
                              ? c.yellowDark
                              : (r.type == 'expense' ? c.redDark : c.greenDark),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      textCtrl.text.trim().isEmpty
                          ? tr('Hasil muncul di sini saat kamu mengetik.', 'The result appears here as you type.')
                          : r == null
                              ? tr('Tidak terbaca sebagai transaksi.', 'Not read as a transaction.')
                              : tr('${r.type == 'expense' ? 'Pengeluaran' : 'Pemasukan'} ${fmt(r.amount)}\nCatatan: ${r.note.isEmpty ? '-' : r.note}', '${r.type == 'expense' ? 'Expense' : 'Income'} ${fmt(r.amount)}\nNote: ${r.note.isEmpty ? '-' : r.note}'),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: textCtrl.text.trim().isEmpty
                            ? c.textMuted
                            : r == null
                                ? c.onYellowDark
                                : (r.type == 'expense' ? c.onRedDark : c.onGreenDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Tutup', 'Close'))),
            ],
          );
        },
      ),
    );
    textCtrl.dispose();
  }

  /// Buka halaman aturan satu aplikasi.
  Future<void> _editSource(NotifSource s, {MissedNotif? sample}) async {
    final samples = data.missed.where((m) => m.pkg == s.pkg).toList();
    String first = '';
    if (sample != null) {
      first = sample.title.isEmpty
          ? sample.text
          : (sample.text.isEmpty ? sample.title : '${sample.title}. ${sample.text}');
    }
    final saved = await openNotifRuleEditor(context, source: s, samples: samples, initialSample: first);
    if (!saved) return;
    // contoh yang kini terbaca tidak perlu tampil lagi di daftar "belum terbaca"
    data.missed.removeWhere((m) =>
        m.pkg == s.pkg &&
        parseNotification(
              title: m.title,
              text: m.text,
              extraExpense: s.expWords,
              extraIncome: s.incWords,
              noteRegex: s.noteRegex,
              looseAmount: true,
            ) !=
            null);
    await _save();
  }

  Future<void> _removeSource(NotifSource s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hapus ${s.label}?', 'Delete ${s.label}?')),
        content: Text(tr('Notifikasi dari aplikasi ini tidak akan dibaca lagi. Aturan khususnya ikut terhapus.', 'Notifications from this app won\'t be read anymore. Its custom rules are deleted too.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Batal', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Hapus', 'Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    data.notifSources.remove(s);
    await _save();
  }

  // ── potongan tampilan ───────────────────────────────────────

  Widget _subheading(String t, {Widget? trailing}) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(t.toUpperCase(),
                style: TextStyle(
                    fontSize: 11, letterSpacing: 0.6, fontWeight: FontWeight.bold, color: c.accent)),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  BoxDecoration _box(AppColors c) => BoxDecoration(
        color: c.bg.withValues(alpha: 0.4),
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(12),
      );

  /// Status akses: satu baris berwarna, dengan tombol kalau belum beres.
  Widget _accessBanner(AppColors c) {
    if (!_checked) return const SizedBox.shrink();
    if (_granted) {
      return _statusLine(c, ok: true, text: tr('Akses notifikasi aktif', 'Notification access on'));
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.redDark, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_off_outlined, color: c.onRedDark, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('DuitKu belum diberi akses notifikasi', 'DuitKu doesn\'t have notification access yet'),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: c.onRedDark)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tr('Kalau saklar DuitKu abu-abu: buka Info app → ⋮ (pojok kanan atas) → "Izinkan setelan terbatas", lalu coba lagi.', 'If the DuitKu switch is greyed out: open App info → ⋮ (top right) → "Allow restricted settings", then try again.'),
            style: TextStyle(fontSize: 11.5, color: c.onRedDark, height: 1.35),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: Text(tr('Beri akses', 'Grant access')),
                onPressed: () async {
                  await NotifListener.requestPermission();
                  await _checkPermission();
                },
              ),
              OutlinedButton(
                onPressed: NotifListener.openAppInfo,
                style: OutlinedButton.styleFrom(foregroundColor: c.onRedDark),
                child: Text(tr('Info app', 'App info')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusLine(AppColors c, {required bool ok, required String text}) => Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.error_outline, size: 18, color: ok ? c.green : c.red),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 12.5, color: ok ? c.green : c.red)),
        ],
      );

  /// Daftar cek supaya layanan tidak dimatikan HP.
  Widget _backgroundPanel(AppColors c) {
    final st = _st;

    Widget item(bool? ok, String title, String desc, String btn, Future<void> Function() onTap) {
      final icon = ok == null ? Icons.radio_button_unchecked : (ok ? Icons.check_circle : Icons.error_outline);
      final col = ok == null ? c.textMuted : (ok ? c.green : c.red);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 18, color: col)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textMain)),
                  const SizedBox(height: 1),
                  Text(desc, style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            // tombol hanya muncul kalau belum beres (atau statusnya tak bisa dicek)
            if (ok != true)
              SizedBox(
                height: 32,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () async => onTap(),
                  child: Text(btn),
                ),
              ),
          ],
        ),
      );
    }

    final allOk = st.service && st.connected && st.battery;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 10, 8),
      decoration: _box(c),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          // terbuka otomatis kalau ada yang belum beres
          key: ValueKey(allOk),
          initiallyExpanded: !allOk,
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          leading: Icon(allOk ? Icons.verified_outlined : Icons.warning_amber_rounded,
              color: allOk ? c.green : c.yellow),
          title: Text(tr('Jalan di latar belakang', 'Running in background'),
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: c.textMain)),
          subtitle: Text(allOk ? tr('Semua beres', 'All set') : tr('Ada yang perlu diatur', 'Something needs attention'),
              style: TextStyle(fontSize: 11.5, color: allOk ? c.green : c.yellow)),
          children: [
            item(st.service, tr('Notifikasi tetap', 'Persistent notification'),
                st.service ? tr('Aktif (ikon dompet di status bar).', 'Active (wallet icon in the status bar).') : tr('Belum jalan. Izinkan notifikasi untuk DuitKu.', 'Not running. Allow notifications for DuitKu.'),
                st.postNotif ? tr('Nyalakan', 'Turn on') : tr('Izinkan', 'Allow'), () async {
              await NotifListener.requestPostNotif();
              await widget.onListenerChanged();
              await _refreshStatus();
            }),
            item(st.connected, tr('Pendengar tersambung', 'Listener connected'),
                st.connected ? tr('Android mengirim notifikasi ke DuitKu.', 'Android is sending notifications to DuitKu.') : tr('Terputus dari Android.', 'Disconnected from Android.'),
                tr('Sambung', 'Connect'), () async {
              await NotifListener.rebind();
              await Future.delayed(const Duration(seconds: 1));
              await _refreshStatus();
            }),
            item(st.battery, tr('Baterai tidak dibatasi', 'Battery unrestricted'),
                st.isXiaomi
                    ? tr('Penghemat baterai → pilih "Tanpa batasan".', 'Battery saver → choose "No restrictions".')
                    : tr('Penggunaan baterai aplikasi → pilih "Tidak dibatasi".', 'App battery usage → choose "Unrestricted".'),
                tr('Buka', 'Open'), NotifListener.openBattery),
            if (st.isXiaomi)
              item(null, tr('Mulai otomatis (Autostart)', 'Autostart'),
                  tr('Nyalakan DuitKu di daftar Autostart. Status ini tidak bisa dicek otomatis.', 'Turn on DuitKu in the Autostart list. This can\'t be checked automatically.'),
                  tr('Buka', 'Open'), NotifListener.openAutostart),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 28, bottom: 4),
              child: Text(
                st.isXiaomi
                    ? tr('Kunci DuitKu di Recent apps (tekan lama kartunya → ikon gembok).', 'Lock DuitKu in Recent apps (long-press its card → lock icon).')
                    : tr('Jangan "Paksa berhenti" DuitKu. Menutup dari Recent apps tidak apa-apa.', 'Don\'t "Force stop" DuitKu. Closing it from Recent apps is fine.'),
                style: TextStyle(fontSize: 11, color: c.textMuted, fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Satu aplikasi sumber: saklar, nama, kantong tujuan, tombol aturan.
  Widget _sourceTile(AppColors c, NotifSource s, List<Account> accounts) {
    final custom = s.expWords.isNotEmpty || s.incWords.isNotEmpty || s.noteRegex.isNotEmpty;
    final missedCount = data.missed.where((m) => m.pkg == s.pkg).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: _box(c),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _editSource(s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.label,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: s.enabled ? c.textMain : c.textMuted)),
                          const SizedBox(height: 2),
                          Text(s.pkg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: c.textMuted)),
                        ],
                      ),
                    ),
                    Switch(
                      value: s.enabled,
                      onChanged: (v) async {
                        s.enabled = v;
                        await _save();
                      },
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, size: 20),
                      onSelected: (v) {
                        if (v == 'rule') _editSource(s);
                        if (v == 'del') _removeSource(s);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'rule', child: Text(tr('Atur cara mengenali', 'Set recognition rules'))),
                        PopupMenuItem(value: 'del', child: Text(tr('Hapus aplikasi', 'Remove app'))),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _tag(c, custom ? Icons.rule : Icons.auto_awesome,
                        custom ? tr('Aturan khusus', 'Custom rules') : tr('Aturan umum', 'General rules'), custom ? c.accent : c.textMuted),
                    if (missedCount > 0)
                      _tag(c, Icons.help_outline, tr('$missedCount belum terbaca', '$missedCount not read'), c.yellow),
                  ],
                ),
                if (accounts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('acc-${s.pkg}-${s.accountId}'),
                      initialValue: accounts.any((a) => a.id == s.accountId) ? s.accountId : '',
                      isExpanded: true,
                      isDense: true,
                      style: TextStyle(fontSize: 13, color: c.textMain),
                      decoration: InputDecoration(
                        labelText: tr('Masuk ke kantong', 'Into wallet'),
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      items: [
                        DropdownMenuItem(value: '', child: Text(tr('Otomatis (tebak dari nama)', 'Automatic (guess from name)'))),
                        for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.label)),
                      ],
                      onChanged: (v) async {
                        s.accountId = (v == null || v.isEmpty) ? null : v;
                        await _save();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tag(AppColors c, IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _missedList(AppColors c) {
    final items = data.missed.reversed.toList();
    return Container(
      decoration: _box(c),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            Builder(builder: (_) {
              final m = items[i];
              final src = data.notifSources.where((x) => x.pkg == m.pkg);
              final name = src.isEmpty ? m.pkg : src.first.label;
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 12, right: 0),
                title: Text(m.text.isEmpty ? m.title : m.text,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                subtitle: Text(src.isEmpty ? name : tr('$name  •  ketuk untuk mengajari', '$name  •  tap to teach'),
                    style: TextStyle(fontSize: 10.5, color: c.textMuted)),
                onTap: src.isEmpty ? null : () => _editSource(src.first, sample: m),
                trailing: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: tr('Buang', 'Discard'),
                  onPressed: () async {
                    data.missed.remove(m);
                    await _save();
                  },
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _diagnostics(AppColors c) {
    String two(int n) => n.toString().padLeft(2, '0');
    final last = _st.lastTime;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(tr('Log diagnosa', 'Diagnostic log'), style: TextStyle(fontSize: 13, color: c.textMain)),
        subtitle: Text(
          _st.connected ? tr('Pendengar tersambung', 'Listener connected') : tr('Pendengar TIDAK tersambung', 'Listener NOT connected'),
          style: TextStyle(fontSize: 11, color: _st.connected ? c.green : c.red),
        ),
        onExpansionChanged: (_) => _refreshStatus(),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.muted, borderRadius: BorderRadius.circular(8)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Tertangkap: ${_st.total}  •  di antrean: ${_st.queue}${last == null ? '' : '\nTerakhir: ${_st.lastPkg}  ${two(last.hour)}:${two(last.minute)}'}', 'Captured: ${_st.total}  •  queued: ${_st.queue}${last == null ? '' : '\nLast: ${_st.lastPkg}  ${two(last.hour)}:${two(last.minute)}'}'),
                  style: TextStyle(fontSize: 11.5, color: c.textMain, height: 1.4),
                ),
                const SizedBox(height: 6),
                if (NotifLog.lines.isEmpty)
                  Text(tr('Belum ada notifikasi yang diproses sejak app dibuka.', 'No notifications processed since the app was opened.'),
                      style: TextStyle(fontSize: 11, color: c.textMuted))
                else
                  for (final l in NotifLog.lines.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(l,
                          style: TextStyle(fontSize: 11, color: c.textMuted, fontFamily: 'monospace')),
                    ),
              ],
            ),
          ),
          Row(
            children: [
              TextButton(onPressed: _refreshStatus, child: Text(tr('Segarkan', 'Refresh'))),
              TextButton(
                onPressed: () async {
                  await NotifListener.rebind();
                  await Future.delayed(const Duration(seconds: 1));
                  await _refreshStatus();
                },
                child: Text(tr('Sambungkan ulang', 'Reconnect')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accounts = data.mode == 'unemployed'
        ? <Account>[]
        : data.employed.accounts.where((a) => !a.isSavings).toList();

    if (!NotifListener.supported) {
      return Text(tr('Fitur ini hanya tersedia di Android.', 'This feature is only available on Android.'), style: TextStyle(fontSize: 12, color: c.textMuted));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── saklar utama ──
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Baca notifikasi pembayaran', 'Read payment notifications'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
                tr('Notifikasi QRIS / transfer masuk ke "Menunggu konfirmasi" di Beranda. Semua diproses di HP ini saja.', 'QRIS / transfer notifications go to "Awaiting confirmation" on Home. Everything is processed on this phone only.'),
                style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3)),
          ),
          value: data.notifEnabled,
          onChanged: _toggle,
        ),
        if (data.notifEnabled) ...[
          const SizedBox(height: 4),
          _accessBanner(c),
          if (_granted) ...[
            const SizedBox(height: 10),
            _backgroundPanel(c),
          ],

          // ── aplikasi ──
          _subheading(tr('Aplikasi yang dibaca (${data.notifSources.length})', 'Apps being read (${data.notifSources.length})')),
          if (data.notifSources.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr('Belum ada aplikasi. Tambahkan di bawah.', 'No apps yet. Add one below.'),
                  style: TextStyle(fontSize: 12, color: c.textMuted)),
            ),
          for (final s in data.notifSources) _sourceTile(c, s, accounts),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(tr('Tambah aplikasi', 'Add app')),
                onPressed: _addSource,
              ),
              TextButton.icon(
                icon: const Icon(Icons.science_outlined, size: 18),
                label: Text(tr('Coba teks', 'Test text')),
                onPressed: _tryParser,
              ),
            ],
          ),

          // ── aplikasi lain yang terdeteksi ──
          if (data.unknownPkgs.isNotEmpty) ...[
            _subheading(tr('Aplikasi lain yang terdeteksi', 'Other detected apps')),
            Text(tr('Notifikasinya memuat nominal. Ketuk untuk ikut dibaca.', 'Their notifications contain amounts. Tap to read them too.'),
                style: TextStyle(fontSize: 11.5, color: c.textMuted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in data.unknownPkgs)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: Text(p, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () => _addSource(pkg: p, label: p.split('.').last),
                  ),
              ],
            ),
          ],

          // ── belum terbaca ──
          if (data.missed.isNotEmpty) ...[
            _subheading(tr('Belum terbaca (${data.missed.length})', 'Not read yet (${data.missed.length})')),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(tr('Ada nominal tapi arah uangnya belum dikenali. Ketuk untuk mengajari DuitKu.', 'Has an amount but the money direction isn\'t recognized. Tap to teach DuitKu.'),
                  style: TextStyle(fontSize: 11.5, color: c.textMuted)),
            ),
            _missedList(c),
          ],

          const SizedBox(height: 8),
          _diagnostics(c),
          Text(
            tr('Kantong "Otomatis" ditebak dari nama (aplikasi BCA → kantong berlabel BCA). Notifikasi yang masuk saat app tertutup muncul di "Menunggu konfirmasi" begitu DuitKu dibuka.', '"Automatic" wallet is guessed from the name (BCA app → wallet labeled BCA). Notifications received while the app is closed appear in "Awaiting confirmation" once DuitKu is opened.'),
            style: TextStyle(fontSize: 11, color: c.textMuted, height: 1.35),
          ),
        ],
      ],
    );
  }
}
