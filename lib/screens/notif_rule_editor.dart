import 'package:flutter/material.dart';
import '../models.dart';
import '../logic.dart';
import '../theme.dart';
import '../notif_parser.dart';
import '../i18n.dart';

/// Halaman penuh untuk mengatur cara DuitKu mengenali transaksi dari satu
/// aplikasi. Hasil uji tampil langsung di atas, jadi kelihatan efek tiap
/// kata penanda sebelum disimpan.
///
/// Mengembalikan true kalau aturan disimpan (sudah ditulis ke [source]).
Future<bool> openNotifRuleEditor(
  BuildContext context, {
  required NotifSource source,
  List<MissedNotif> samples = const [],
  String initialSample = '',
}) async {
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => _RuleEditorPage(source: source, samples: samples, initialSample: initialSample),
    ),
  );
  return ok == true;
}

class _RuleEditorPage extends StatefulWidget {
  final NotifSource source;
  final List<MissedNotif> samples;
  final String initialSample;
  const _RuleEditorPage({required this.source, required this.samples, required this.initialSample});

  @override
  State<_RuleEditorPage> createState() => _RuleEditorPageState();
}

class _RuleEditorPageState extends State<_RuleEditorPage> {
  late final TextEditingController _label;
  late final TextEditingController _sample;
  late final TextEditingController _regex;
  final _expInput = TextEditingController();
  final _incInput = TextEditingController();
  late List<String> _exp;
  late List<String> _inc;

  @override
  void initState() {
    super.initState();
    final s = widget.source;
    _label = TextEditingController(text: s.label);
    _regex = TextEditingController(text: s.noteRegex);
    _exp = [...s.expWords];
    _inc = [...s.incWords];
    var first = widget.initialSample;
    if (first.isEmpty && widget.samples.isNotEmpty) first = _joined(widget.samples.last);
    _sample = TextEditingController(text: first);
  }

  @override
  void dispose() {
    _label.dispose();
    _sample.dispose();
    _regex.dispose();
    _expInput.dispose();
    _incInput.dispose();
    super.dispose();
  }

  String _joined(MissedNotif m) =>
      m.title.isEmpty ? m.text : (m.text.isEmpty ? m.title : '${m.title}. ${m.text}');

  String? get _regexError {
    final r = _regex.text.trim();
    if (r.isEmpty) return null;
    try {
      RegExp(r);
      return null;
    } on FormatException {
      return tr('Pola tidak valid', 'Invalid pattern');
    }
  }

  ParsedTx? _test() {
    if (_sample.text.trim().isEmpty) return null;
    return parseNotification(
      title: '',
      text: _sample.text,
      extraExpense: _exp,
      extraIncome: _inc,
      noteRegex: _regexError == null ? _regex.text.trim() : '',
      looseAmount: true,
    );
  }

  /// Tambah kata dari kotak input; koma memisahkan beberapa kata sekaligus.
  void _addWords(TextEditingController ctl, List<String> into) {
    final words = ctl.text
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty && !into.contains(e));
    setState(() {
      into.addAll(words);
      ctl.clear();
    });
  }

  void _save() {
    if (_regexError != null) return;
    // kata yang masih diketik tapi belum ditekan "+" ikut disimpan
    if (_expInput.text.trim().isNotEmpty) _addWords(_expInput, _exp);
    if (_incInput.text.trim().isNotEmpty) _addWords(_incInput, _inc);
    final s = widget.source;
    final l = _label.text.trim();
    if (l.isNotEmpty) s.label = l;
    s.expWords = [..._exp];
    s.incWords = [..._inc];
    s.noteRegex = _regex.text.trim();
    Navigator.pop(context, true);
  }

  // ── tampilan ────────────────────────────────────────────────

  Widget _heading(String n, String t, [String? sub]) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: c.accentDark,
            child: Text(n, style: TextStyle(fontSize: 11, color: c.onAccentDark, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: c.textMain)),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(sub, style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.35)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultCard() {
    final c = context.colors;
    final r = _test();
    final empty = _sample.text.trim().isEmpty;
    final Color bg;
    final Color fg;
    final IconData icon;
    final String head;
    final String sub;
    if (empty) {
      bg = c.muted;
      fg = c.textMuted;
      icon = Icons.content_paste;
      head = tr('Tempel contoh notifikasi di bawah', 'Paste a sample notification below');
      sub = tr('Hasil bacaan akan muncul di sini.', 'The result will appear here.');
    } else if (r == null) {
      bg = c.yellowDark;
      fg = c.onYellowDark;
      icon = Icons.help_outline;
      head = tr('Belum terbaca sebagai transaksi', 'Not read as a transaction yet');
      sub = tr('Tambahkan kata khas dari notifikasi ini ke penanda KELUAR atau MASUK.', 'Add a distinctive word from this notification to the OUT or IN markers.');
    } else if (r.type == 'expense') {
      bg = c.redDark;
      fg = c.onRedDark;
      icon = Icons.north_east;
      head = tr('Pengeluaran ${fmt(r.amount)}', 'Expense ${fmt(r.amount)}');
      sub = tr('Catatan: ${r.note.isEmpty ? '-' : r.note}', 'Note: ${r.note.isEmpty ? '-' : r.note}');
    } else {
      bg = c.greenDark;
      fg = c.onGreenDark;
      icon = Icons.south_west;
      head = tr('Pemasukan ${fmt(r.amount)}', 'Income ${fmt(r.amount)}');
      sub = tr('Catatan: ${r.note.isEmpty ? '-' : r.note}', 'Note: ${r.note.isEmpty ? '-' : r.note}');
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(head, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: fg)),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(sub, style: TextStyle(fontSize: 12, color: fg, height: 1.3)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wordGroup({
    required String title,
    required String hint,
    required Color color,
    required List<String> words,
    required TextEditingController input,
  }) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: c.textMain)),
            ],
          ),
          const SizedBox(height: 8),
          if (words.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(tr('Belum ada kata khusus. Kata umum sudah dikenali otomatis.', 'No custom words yet. Common words are recognized automatically.'),
                  style: TextStyle(fontSize: 11.5, color: c.textMuted)),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final w in words)
                  InputChip(
                    label: Text(w, style: const TextStyle(fontSize: 12.5)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onDeleted: () => setState(() => words.remove(w)),
                  ),
              ],
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  style: const TextStyle(fontSize: 14),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addWords(input, words),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.add, size: 20),
                tooltip: tr('Tambah', 'Add'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _addWords(input, words),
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
    final s = widget.source;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Aturan ${s.label}', '${s.label} rules'), style: const TextStyle(fontSize: 17)),
            Text(s.pkg, style: TextStyle(fontSize: 11, color: c.textMuted)),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // hasil selalu di atas supaya terlihat saat mengubah kata penanda
            _resultCard(),

            _heading('1', tr('Contoh notifikasi', 'Sample notification'),
                tr('Tempel teks notifikasi asli dari aplikasi ini untuk menguji aturan.', 'Paste a real notification from this app to test the rules.')),
            if (widget.samples.isNotEmpty) ...[
              Text(tr('Notifikasi yang belum terbaca (ketuk untuk memakai):', 'Unread notifications (tap to use):'),
                  style: TextStyle(fontSize: 11.5, color: c.textMuted)),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.samples.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final m = widget.samples[widget.samples.length - 1 - i];
                    final t = _joined(m);
                    return ActionChip(
                      label: SizedBox(
                        width: 160,
                        child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      ),
                      onPressed: () => setState(() => _sample.text = t),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _sample,
              minLines: 3,
              maxLines: 6,
              style: const TextStyle(fontSize: 14),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('mis. Pembayaran QRIS Rp25.000 ke Warung Bu Sri berhasil', 'e.g. Pembayaran QRIS Rp25.000 ke Warung Bu Sri berhasil'),
                hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                border: const OutlineInputBorder(),
                suffixIcon: _sample.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => setState(() => _sample.clear()),
                      ),
              ),
            ),

            _heading('2', tr('Cara mengenali transaksi', 'How to recognize transactions'),
                tr('Kata umum (pembayaran, transfer ke, menerima, dana masuk, dll) sudah dikenali. Tambahkan kata khas aplikasi ini kalau hasil di atas belum benar.', 'Common Indonesian words (pembayaran, transfer ke, menerima, dana masuk, etc) are already recognized. Add words specific to this app if the result above is wrong.')),
            _wordGroup(
              title: tr('Penanda uang KELUAR', 'Money OUT markers'),
              hint: tr('Ketik kata, mis. belanja', 'Type a word, e.g. belanja'),
              color: c.red,
              words: _exp,
              input: _expInput,
            ),
            _wordGroup(
              title: tr('Penanda uang MASUK', 'Money IN markers'),
              hint: tr('Ketik kata, mis. dana masuk', 'Type a word, e.g. dana masuk'),
              color: c.green,
              words: _inc,
              input: _incInput,
            ),

            _heading('3', tr('Nama & catatan', 'Name & note')),
            TextField(
              controller: _label,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                labelText: tr('Nama aplikasi', 'App name'),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 4),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                initiallyExpanded: _regex.text.isNotEmpty,
                title: Text(tr('Pola catatan (lanjutan)', 'Note pattern (advanced)'), style: TextStyle(fontSize: 13.5)),
                subtitle: Text(tr('Opsional. Kosongkan untuk otomatis.', 'Optional. Leave empty for automatic.'),
                    style: TextStyle(fontSize: 11, color: c.textMuted)),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                children: [
                  TextField(
                    controller: _regex,
                    style: const TextStyle(fontSize: 14, fontFamily: 'monospace'),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Regex',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      errorText: _regexError,
                      helperText: tr('Bagian dalam kurung ( ) pertama jadi catatan.\nContoh: ',
                              'The first part in parentheses ( ) becomes the note.\nExample: ') +
                          r'ke\s+([^.]+)   →   "Warung Bu Sri"',
                      helperMaxLines: 3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.check),
              label: Text(tr('Simpan aturan', 'Save rules')),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              onPressed: _regexError == null ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}
