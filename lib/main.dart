import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'models.dart';
import 'logic.dart';
import 'theme.dart';
import 'notif_service.dart';
import 'i18n.dart';
import 'screens/beranda_tab.dart';
import 'screens/alokasi_tab.dart';
import 'screens/riwayat_tab.dart';
import 'screens/pengaturan_tab.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  runApp(const DuitKuApp());
}

class DuitKuApp extends StatelessWidget {
  const DuitKuApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DuitKu',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  AppData? data;
  int tabIndex = 0;
  Timer? _timer;
  String _currentDate = todayStr();
  StreamSubscription<dynamic>? _notifSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (todayStr() != _currentDate) {
        _currentDate = todayStr();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pasang ulang saat kembali ke aplikasi: jaga-jaga jalur ke layanan
    // notifikasi terputus selama aplikasi di latar belakang.
    if (state == AppLifecycleState.resumed) _syncListener();
  }

  Future<void> _load() async {
    final d = await Store.load();
    L.lang = d.lang;
    await NotifListener.setLang(d.lang);
    await NotifListener.setReminder(d.reminderOn, d.reminderMinutes);
    if (mounted) setState(() => data = d);
    await _syncListener();
  }

  /// Nyalakan / matikan layanan latar belakang sesuai saklar & izin, lalu
  /// proses notifikasi yang tertangkap selama app tertutup.
  Future<void> _syncListener({bool force = false}) async {
    final d = data;
    if (!NotifListener.supported) return;
    final want = d != null && d.notifEnabled;
    final granted = want && await NotifListener.hasPermission();

    // Layanan native yang benar-benar menangkap notifikasi (jalan terus
    // walau app ditutup) + notifikasi tetap seperti VPN.
    if (d != null) {
      await NotifListener.syncSources(d);
      if (cleanMissedPromos(d)) await Store.save(d);
    }
    await NotifListener.setEnabled(granted);

    if (!granted) {
      await _notifSub?.cancel();
      _notifSub = null;
      NotifLog.listening = false;
      return;
    }
    if (_notifSub == null || force) {
      await _notifSub?.cancel();
      _notifSub = NotifListener.events()?.listen(
        (_) => _drainQueue(),
        onError: (Object err) => NotifLog.add('colekan error: $err'),
      );
      NotifLog.listening = true;
    }
    await _drainQueue();
  }

  bool _draining = false;

  /// Ambil semua notifikasi dari antrean native, masukkan ke "Menunggu
  /// konfirmasi", simpan, baru hapus dari antrean (jadi aman kalau crash).
  Future<void> _drainQueue() async {
    final d = data;
    if (d == null || _draining) return;
    _draining = true;
    try {
      final items = await NotifListener.readQueue();
      if (items.isEmpty) return;
      var changed = false;
      for (final q in items) {
        try {
          if (ingestNotification(d, pkg: q.pkg, title: q.title, text: q.text, now: q.time)) {
            changed = true;
          }
        } catch (err) {
          NotifLog.add('error memproses: $err');
        }
      }
      if (changed) await _refresh();
      await NotifListener.ackQueue(items.length);
    } finally {
      _draining = false;
    }
  }

  Future<void> _refresh() async {
    if (data != null) {
      data!.revision++;
      await Store.save(data!);
      // bahasa bisa baru diganti di Pengaturan
      if (L.lang != data!.lang) L.lang = data!.lang;
      await NotifListener.setLang(data!.lang);
      await NotifListener.setReminder(data!.reminderOn, data!.reminderMinutes);
    }
    if (mounted) setState(() {});
  }

  Future<void> _importData(AppData newData) async {
    await Store.save(newData);
    L.lang = newData.lang;
    await NotifListener.setLang(newData.lang);
    await NotifListener.setReminder(newData.reminderOn, newData.reminderMinutes);
    if (mounted) setState(() => data = newData);
    await _syncListener();
  }

  @override
  Widget build(BuildContext context) {
    if (data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final mode = data!.mode;
    final modeLabel = mode == 'unemployed' ? tr('Pengangguran', 'Unemployed') : tr('Bekerja', 'Employed');
    final modeColor = mode == 'unemployed' ? context.colors.tertiary : context.colors.secondary;
    final dateStr = DateFormat('EEEE, d MMMM yyyy', L.en ? 'en_US' : 'id_ID').format(DateTime.now());

    final tabs = [
      BerandaTab(data: data!, onChanged: _refresh),
      AlokasiTab(data: data!, onChanged: _refresh),
      RiwayatTab(data: data!, onChanged: _refresh, active: tabIndex == 2),
      PengaturanTab(
        data: data!,
        onChanged: _refresh,
        onImport: _importData,
        onListenerChanged: _syncListener,
      ),
    ];

    // Kunci per bahasa: ganti bahasa = seluruh tampilan dibangun ulang,
    // termasuk widget `const` yang biasanya dilewati Flutter.
    return KeyedSubtree(
      key: ValueKey('lang-${data!.lang}'),
      child: Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('💰 DuitKu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(border: Border.all(color: modeColor), borderRadius: BorderRadius.circular(4)),
              child: Text(modeLabel, style: TextStyle(fontSize: 10, color: modeColor)),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: Text(dateStr, style: TextStyle(fontSize: 11, color: context.colors.textMuted))),
          ),
        ],
      ),
      body: IndexedStack(index: tabIndex, children: tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabIndex,
        onDestinationSelected: (i) => setState(() => tabIndex = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.checklist), label: tr('Beranda', 'Home')),
          NavigationDestination(icon: const Icon(Icons.tune), label: tr('Alokasi', 'Budget')),
          NavigationDestination(icon: const Icon(Icons.history), label: tr('Riwayat', 'History')),
          NavigationDestination(icon: const Icon(Icons.settings), label: tr('Pengaturan', 'Settings')),
        ],
      ),
      ),
    );
  }
}
