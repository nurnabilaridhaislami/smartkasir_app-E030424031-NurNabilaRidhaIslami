import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaksi.dart';

// Helper Pembuatan Dokumen PDF Struk Thermal & Laporan Omzet Harian (Live Tweak 3 Modul 14)
class PdfReceiptHelper {
  static final _currency = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  // Memuat identitas toko dari SharedPreferences untuk header & footer struk
  static Future<Map<String, String>> _loadStoreProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'nama': prefs.getString('nama_toko') ?? 'SmartKasir Poliban',
      'alamat':
          prefs.getString('alamat_toko') ??
          'Jl. Brigjend H. Hasan Basry, Banjarmasin',
      'wa': prefs.getString('no_wa') ?? '081234567890',
      'ig': prefs.getString('ig_toko') ?? '@smartkasir_poliban',
      'footer':
          prefs.getString('footer_struk') ??
          'Terima Kasih Atas Kunjungan Anda!',
    };
  }

  static String _formatTanggal(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    } catch (_) {
      return isoString;
    }
  }

  // Menghasilkan bytes PDF format struk thermal 80mm
  static Future<Uint8List> buildStrukThermalPdf({
    required Transaksi transaksi,
    required List<DetailTransaksi> details,
    String? kasirName,
    String? pelangganName,
    double? subtotalSebelumDiskon,
    double? diskonMember,
  }) async {
    final store = await _loadStoreProfile();
    final doc = pw.Document();

    final calculatedSubtotal =
        subtotalSebelumDiskon ??
        details.fold<double>(0.0, (sum, d) => sum + d.subtotal);
    final calculatedDiskon =
        diskonMember ??
        (calculatedSubtotal > transaksi.totalBelanja
            ? calculatedSubtotal - transaksi.totalBelanja
            : 0.0);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(10),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header Toko
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text(
                      store['nama']!.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      store['alamat']!,
                      style: const pw.TextStyle(fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                    pw.Text(
                      'WA: ${store['wa']} | IG: ${store['ig']}',
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.center,
                    ),
                  ],
                ),
              ),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),

              // Info Faktur
              pw.Text(
                'No Faktur : ${transaksi.nomorFaktur}',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                'Tanggal   : ${_formatTanggal(transaksi.tanggalTransaksi)}',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Text(
                'Kasir     : ${kasirName ?? transaksi.namaKaryawan ?? "Kasir"}',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Text(
                'Pelanggan : ${pelangganName ?? transaksi.namaPelanggan ?? "Pelanggan Umum"}',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Text(
                'Metode    : ${transaksi.metodePembayaran}',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),

              // Rincian Item
              ...details.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        item.namaProduk,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            '  ${item.jumlahQty} x ${_currency.format(item.hargaSatuan)}',
                            style: const pw.TextStyle(fontSize: 8),
                          ),
                          pw.Text(
                            _currency.format(item.subtotal),
                            style: const pw.TextStyle(fontSize: 8),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),

              // Total & Pembayaran
              if (calculatedDiskon > 0) ...[
                _buildRow('Subtotal', _currency.format(calculatedSubtotal)),
                _buildRow(
                  'Diskon Member (5%)',
                  '-${_currency.format(calculatedDiskon)}',
                ),
              ],
              _buildRow(
                'TOTAL',
                _currency.format(transaksi.totalBelanja),
                bold: true,
                fontSize: 10,
              ),
              _buildRow('Bayar', _currency.format(transaksi.nominalBayar)),
              _buildRow('Kembali', _currency.format(transaksi.nominalKembali)),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),

              // Footer Struk
              pw.Center(
                child: pw.Text(
                  store['footer']!,
                  style: const pw.TextStyle(fontSize: 8),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildRow(
    String label,
    String value, {
    bool bold = false,
    double fontSize = 8.5,
  }) {
    final style = pw.TextStyle(
      fontSize: fontSize,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: style),
        pw.Text(value, style: style),
      ],
    );
  }

  // Mencetak atau menyimpan Struk Thermal ke PDF melalui dialog sistem
  static Future<void> cetakAtauSimpanStruk({
    required Transaksi transaksi,
    required List<DetailTransaksi> details,
    String? kasirName,
    String? pelangganName,
    double? subtotalSebelumDiskon,
    double? diskonMember,
  }) async {
    final bytes = await buildStrukThermalPdf(
      transaksi: transaksi,
      details: details,
      kasirName: kasirName,
      pelangganName: pelangganName,
      subtotalSebelumDiskon: subtotalSebelumDiskon,
      diskonMember: diskonMember,
    );
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Struk_${transaksi.nomorFaktur}.pdf',
    );
  }

  // Menghasilkan bytes PDF Laporan Ringkasan Omzet Harian & Daftar Transaksi (A4)
  static Future<Uint8List> buildLaporanOmzetPdf({
    required Map<String, dynamic> ringkasanOmzet,
    required List<Transaksi> daftarTransaksi,
  }) async {
    final store = await _loadStoreProfile();
    final doc = pw.Document();

    final omzet = (ringkasanOmzet['total_omzet'] as num?)?.toDouble() ?? 0.0;
    final totalTrx = (ringkasanOmzet['total_transaksi'] as int?) ?? 0;
    final totalItem = (ringkasanOmzet['total_item_terjual'] as int?) ?? 0;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          // Header Laporan
          pw.Text(
            'LAPORAN PENJUALAN & OMZET KASIR',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${store['nama']} - ${store['alamat']}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.Text(
            'Dicetak pada: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
          pw.Divider(height: 20),

          // Ringkasan Omzet Hari Ini
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.blue50,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Omzet Hari Ini',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      _currency.format(omzet),
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Total Transaksi',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      '$totalTrx Faktur',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Produk Terjual',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      '$totalItem Pcs',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Tabel Daftar Transaksi
          pw.Text(
            'Daftar Faktur Transaksi',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'No Faktur',
              'Tanggal',
              'Kasir',
              'Pelanggan',
              'Metode',
              'Item',
              'Total',
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo900),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            data: daftarTransaksi.map((trx) {
              return [
                trx.nomorFaktur,
                _formatTanggal(trx.tanggalTransaksi),
                trx.namaKaryawan ?? 'Kasir',
                trx.namaPelanggan ?? 'Umum',
                trx.metodePembayaran,
                '${trx.totalItem}',
                _currency.format(trx.totalBelanja),
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return doc.save();
  }

  // Mencetak atau menyimpan Laporan Omzet ke PDF melalui dialog sistem
  static Future<void> cetakAtauSimpanLaporanOmzet({
    required Map<String, dynamic> ringkasanOmzet,
    required List<Transaksi> daftarTransaksi,
  }) async {
    final bytes = await buildLaporanOmzetPdf(
      ringkasanOmzet: ringkasanOmzet,
      daftarTransaksi: daftarTransaksi,
    );
    final dateCode = DateFormat('yyyyMMdd').format(DateTime.now());
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Laporan_Omzet_$dateCode.pdf',
    );
  }
}
