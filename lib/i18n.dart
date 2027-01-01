/// Dua bahasa: Indonesia (bawaan) dan English.
///
/// Cara pakai di mana saja: `tr('Simpan', 'Save')`. Teks Indonesia ditulis
/// pertama supaya kode tetap gampang dibaca. Bahasa aktif diatur dari
/// Pengaturan dan disimpan di data (`AppData.lang`).
library;

class L {
  L._();

  /// 'id' atau 'en'.
  static String lang = 'id';

  static bool get en => lang == 'en';

  /// Nama hari pendek, Senin = 0 ... Minggu = 6 (sama dengan pythonWeekday).
  static List<String> get dayShort =>
      en ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'] : const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  /// Nama hari panjang, Senin = 0 ... Minggu = 6.
  static List<String> get dayLong => en
      ? const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
      : const ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

  /// Nama bulan pendek, Januari = 0.
  static List<String> get monthShort => en
      ? const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
      : const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

  /// Nama bulan panjang, Januari = 0.
  static List<String> get monthLong => en
      ? const [
          'January', 'February', 'March', 'April', 'May', 'June',
          'July', 'August', 'September', 'October', 'November', 'December'
        ]
      : const [
          'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
          'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
        ];
}

/// Pilih teks sesuai bahasa aktif.
String tr(String id, String en) => L.en ? en : id;
