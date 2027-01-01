import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'models.dart';
import 'i18n.dart';

/// ─────────────────────────────────────────────────────────────
/// Import / Export data.json
///
/// Export: user pilih lokasi + nama file lewat dialog "Save As"
///
/// Import: buka file picker, user pilih file .json 
/// ─────────────────────────────────────────────────────────────
class ImportExport {
  static String _timestampName([String prefix = 'duitku_export', String ext = 'json']) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${prefix}_${t.year}${two(t.month)}${two(t.day)}_'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}.$ext';
  }

  /// Susun CSV dari [entries] (urutan dipertahankan). Pemisah titik koma (;)
  /// karena Excel berbahasa Indonesia memakainya; Google Sheets tetap mengenali.
  static String buildCsv(
    List<HistoryEntry> entries, {
    required String Function(String? id) accountLabel,
    required String Function(String? id) itemLabel,
  }) {
    String esc(String v) {
      var s = v;
      // cegah rumus tak sengaja saat dibuka di spreadsheet
      if (s.isNotEmpty && '=+-@'.contains(s[0])) s = "'$s";
      if (s.contains(';') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
        s = '"${s.replaceAll('"', '""')}"';
      }
      return s;
    }

    String numStr(double a) =>
        a == a.roundToDouble() ? a.round().toString() : a.toStringAsFixed(2).replaceAll('.', ',');

    String jenis(HistoryEntry e) {
      switch (e.kind) {
        case 'salary':
          return tr('Gaji', 'Salary');
        case 'transfer':
          return tr('Pindah', 'Transfer');
        case 'adjust':
          return tr('Penyesuaian', 'Adjustment');
      }
      return tr('Transaksi', 'Transaction');
    }

    final b = StringBuffer(tr('Tanggal;Arah;Jenis;Catatan;Jumlah;Kantong;Ke Kantong;Pos\r\n', 'Date;Direction;Kind;Note;Amount;Wallet;To Wallet;Item\r\n'));
    for (final e in entries) {
      b.write([
        e.date,
        e.type == 'income' ? tr('Masuk', 'In') : tr('Keluar', 'Out'),
        jenis(e),
        esc(e.note),
        numStr(e.amount),
        esc(accountLabel(e.accountId)),
        esc(accountLabel(e.toAccountId)),
        esc(itemLabel(e.itemId)),
      ].join(';'));
      b.write('\r\n');
    }
    return b.toString();
  }

  /// Simpan [csv] lewat dialog "Save As". Return path, atau null kalau user batal.
  static Future<String?> exportCsv(String csv) async {
    // BOM UTF-8 supaya Excel membaca huruf dengan benar
    final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: tr('Simpan riwayat DuitKu (CSV)', 'Save DuitKu history (CSV)'),
      fileName: _timestampName('duitku_riwayat', 'csv'),
      type: FileType.custom,
      allowedExtensions: ['csv'],
      bytes: bytes,
    );
    if (savedPath == null) return null;
    try {
      final f = File(savedPath);
      final existing = await f.exists() ? await f.readAsBytes() : null;
      if (existing == null || existing.isEmpty) await f.writeAsBytes(bytes);
    } catch (_) {}
    return savedPath;
  }

  /// Export [data] ke file .json lewat dialog "Save As" bawaan OS.
  /// Return path file yang tersimpan, atau null kalau user batal.
  static Future<String?> exportData(AppData data) async {
    final jsonStr = const JsonEncoder.withIndent('  ').convert(data.toJson());
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));

    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: tr('Simpan backup DuitKu', 'Save DuitKu backup'),
      fileName: _timestampName(),
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: bytes, // dipakai file_picker utk langsung menulis isinya
    );
    if (savedPath == null) return null; // user batal

    try {
      final f = File(savedPath);
      final existing = await f.exists() ? await f.readAsBytes() : null;
      if (existing == null || existing.isEmpty) {
        await f.writeAsBytes(bytes);
      }
    } catch (_) {

    }

    return savedPath;
  }

  /// Buka file picker untuk pilih file .json, lalu parse jadi AppData.
  static Future<AppData?> pickAndParseImportFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null; // user batal

    final picked = result.files.single;
    String content;
    if (picked.bytes != null) {
      content = utf8.decode(picked.bytes!);
    } else if (picked.path != null) {
      content = await File(picked.path!).readAsString();
    } else {
      throw Exception(tr('File tidak bisa dibaca dari perangkat ini', 'The file can\'t be read from this device'));
    }

    late final dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      throw Exception(tr('File bukan JSON yang valid', 'The file is not valid JSON'));
    }

    if (decoded is! Map<String, dynamic> ||
        !decoded.containsKey('mode') ||
        !decoded.containsKey('unemployed') ||
        !decoded.containsKey('employed')) {
      throw Exception(tr('File ini bukan data DuitKu (format tidak cocok)', 'This file is not DuitKu data (format mismatch)'));
    }

    try {
      return AppData.fromJson(decoded);
    } catch (e) {
      throw Exception(tr('Isi file tidak lengkap / rusak: $e', 'The file is incomplete / corrupted: $e'));
    }
  }
}
