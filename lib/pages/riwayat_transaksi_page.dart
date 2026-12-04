// Layar Riwayat Penjualan & Rekapitulasi Omzet Kasir SmartKasir
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helpers/database_helper.dart';
import '../helpers/pdf_receipt_helper.dart';
import '../helpers/thermal_receipt_helper.dart';
import '../models/transaksi.dart';

class RiwayatTransaksiPage extends StatefulWidget {
  const RiwayatTransaksiPage({super.key});

  @override
  State<RiwayatTransaksiPage> createState() => _RiwayatTransaksiPageState();
}

class _RiwayatTransaksiPageState extends State<RiwayatTransaksiPage> {
  // Format mata uang Rupiah
  final _currency = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  // Future daftar transaksi, ringkasan omzet, dan top produk terlaris (Minggu 15)
  late Future<List<Transaksi>> _transaksiFuture;
  late Future<Map<String, dynamic>> _omzetFuture;
  late Future<List<Map<String, dynamic>>> _topProdukFuture;
  bool _filterTopHariIni = true;

  @override
  void initState() {
    super.initState();
    _muatDataRiwayat();
  }

  // Memuat data transaksi, ringkasan omzet hari ini, dan produk terlaris dari SQLite
  void _muatDataRiwayat() {
    setState(() {
      _transaksiFuture = DatabaseHelper.instance.getAllTransaksi();
      _omzetFuture = DatabaseHelper.instance.getRingkasanOmzetHariIni();
      _topProdukFuture = DatabaseHelper.instance.getTopProdukTerlaris(
        limit: 5,
        hariIniSaja: _filterTopHariIni,
      );
    });
  }

  // Membuka modal dialog rincian barang belanjaan pada suatu faktur
  void _tampilkanDetailTransaksi(Transaksi trx) async {
    final details = await DatabaseHelper.instance.getDetailTransaksi(trx.id!);
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.receipt_long, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  trx.nomorFaktur,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info Metadata Transaksi
                Text(
                  'Waktu: ${_formatTanggal(trx.tanggalTransaksi)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                Text(
                  'Kasir: ${trx.namaKaryawan ?? "Kasir"}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'Pelanggan: ${trx.namaPelanggan ?? "Pelanggan Umum"}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'Metode: ${trx.metodePembayaran}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(height: 20),

                // Rincian Daftar Barang
                const Text(
                  'Rincian Belanja:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                ...details.map(
                  (d) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.namaProduk,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${_currency.format(d.hargaSatuan)} x ${d.jumlahQty}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _currency.format(d.subtotal),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 20),

                // Ringkasan Pembayaran
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Tagihan:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      _currency.format(trx.totalBelanja),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Nominal Bayar:', style: TextStyle(fontSize: 12)),
                    Text(
                      _currency.format(trx.nominalBayar),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Kembalian:', style: TextStyle(fontSize: 12)),
                    Text(
                      _currency.format(trx.nominalKembali),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
            // [BARU MINGGU 15]: Tombol Cetak / Kirim Struk Thermal 58mm dari Riwayat Faktur
            OutlinedButton.icon(
              icon: const Icon(Icons.print_outlined, size: 16),
              label: const Text('Struk Thermal 58mm'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1E3A8A),
                side: const BorderSide(color: Color(0xFF1E3A8A)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                ThermalReceiptHelper.showThermalPreviewDialog(
                  context,
                  transaksi: trx,
                  details: details,
                );
              },
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.print, size: 16),
              label: const Text('Cetak / PDF Struk'),
              onPressed: () async {
                await PdfReceiptHelper.cetakAtauSimpanStruk(
                  transaksi: trx,
                  details: details,
                );
              },
            ),
          ],
        );
      },
    );
  }

  // Mengekspor ringkasan omzet & daftar faktur transaksi ke dokumen PDF
  Future<void> _eksporLaporanOmzetPdf() async {
    final ringkasan = await DatabaseHelper.instance.getRingkasanOmzetHariIni();
    final daftar = await DatabaseHelper.instance.getAllTransaksi();
    await PdfReceiptHelper.cetakAtauSimpanLaporanOmzet(
      ringkasanOmzet: ringkasan,
      daftarTransaksi: daftar,
    );
  }

  // Format string ISO 8601 ke tanggal manusiawi
  String _formatTanggal(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      return DateFormat('dd MMM yyyy, HH:mm').format(dt);
    } catch (_) {
      return isoString;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Riwayat Penjualan & Laporan'),
        centerTitle: true,
        actions: [
          // [BARU MINGGU 15]: Tombol Ekspor Laporan Rekap Penjualan CSV
          IconButton(
            icon: const Icon(Icons.table_view),
            tooltip: 'Ekspor Rekap CSV',
            onPressed: () async {
              final listTrx = await _transaksiFuture;
              if (!context.mounted) return;
              ThermalReceiptHelper.showCsvExportDialog(
                context,
                listTransaksi: listTrx,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Ekspor Laporan PDF',
            onPressed: _eksporLaporanOmzetPdf,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan Laporan',
            onPressed: _muatDataRiwayat,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _muatDataRiwayat(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. BANNER RINGKASAN OMZET HARI INI
              FutureBuilder<Map<String, dynamic>>(
                future: _omzetFuture,
                builder: (context, snapshot) {
                  final omzet = snapshot.data?['total_omzet'] ?? 0.0;
                  final totalTrx = snapshot.data?['total_transaksi'] ?? 0;
                  final totalItem = snapshot.data?['total_item_terjual'] ?? 0;

                  return Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    color: const Color(0xFF1E3A8A),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Omzet Penjualan Hari Ini',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  DateFormat('dd MMMM yyyy').format(DateTime.now()),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _currency.format(omzet),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Divider(color: Colors.white24, height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Total Transaksi',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      '$totalTrx Faktur',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Produk Terjual',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      '$totalItem Pcs',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white54),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.picture_as_pdf, size: 15),
                                label: const Text(
                                  'Ekspor PDF',
                                  style: TextStyle(fontSize: 11),
                                ),
                                onPressed: _eksporLaporanOmzetPdf,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              // 2. [BARU MINGGU 15]: ANALITIK TOP PRODUK TERLARIS (GROUP BY SQLITE)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.trending_up, color: Color(0xFF1E3A8A), size: 20),
                      SizedBox(width: 6),
                      Text(
                        'Analitik Top Produk Terlaris',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                    ],
                  ),
                  ChoiceChip(
                    label: Text(
                      _filterTopHariIni ? 'Hari Ini' : 'Semua',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _filterTopHariIni
                            ? Colors.white
                            : const Color(0xFF1E3A8A),
                      ),
                    ),
                    selected: _filterTopHariIni,
                    selectedColor: const Color(0xFF1E3A8A),
                    backgroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    onSelected: (val) {
                      setState(() {
                        _filterTopHariIni = val;
                        _topProdukFuture = DatabaseHelper.instance
                            .getTopProdukTerlaris(
                              limit: 5,
                              hariIniSaja: _filterTopHariIni,
                            );
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _topProdukFuture,
                builder: (context, snapshot) {
                  final topList = snapshot.data ?? [];
                  if (topList.isEmpty) {
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'Belum ada data analitik produk terjual.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    );
                  }

                  return Card(
                    elevation: 1,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: List.generate(topList.length, (i) {
                          final row = topList[i];
                          final nama =
                              row['nama_produk']?.toString() ?? 'Produk';
                          final totalQty =
                              (row['total_qty'] as num?)?.toInt() ?? 0;
                          final totalOmzet =
                              (row['total_omzet'] as num?)?.toDouble() ?? 0.0;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: i == 0
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFF1E3A8A)
                                          .withValues(alpha: 0.1),
                                  child: Text(
                                    '#${i + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: i == 0
                                          ? const Color(0xFF0F172A)
                                          : const Color(0xFF1E3A8A),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nama,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Terjual: $totalQty Pcs',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _currency.format(totalOmzet),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1E3A8A),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              // 3. JUDUL DAFTAR TRANSAKSI
              const Text(
                'Daftar Faktur Transaksi',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E3A8A),
                ),
              ),
              const SizedBox(height: 10),

              // 3. DAFTAR KARTU FAKTUR DARI SQLITE
              FutureBuilder<List<Transaksi>>(
                future: _transaksiFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Terjadi kesalahan: ${snapshot.error}'),
                    );
                  }
                  final daftar = snapshot.data ?? [];
                  if (daftar.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 60,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Belum ada transaksi tercatat',
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: daftar.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final trx = daftar[index];
                      return Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        color: Colors.white,
                        child: ListTile(
                          onTap: () => _tampilkanDetailTransaksi(trx),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor:
                                const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                            child: const Icon(
                              Icons.point_of_sale,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                          title: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  trx.nomorFaktur,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: trx.metodePembayaran == 'TUNAI'
                                      ? Colors.green.shade50
                                      : Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  trx.metodePembayaran,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: trx.metodePembayaran == 'TUNAI'
                                        ? Colors.green.shade800
                                        : Colors.blue.shade800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(
                                '${_formatTanggal(trx.tanggalTransaksi)} • ${trx.totalItem} Item',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                'Kasir: ${trx.namaKaryawan ?? "Ahmad"} | Member: ${trx.namaPelanggan ?? "Umum"}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _currency.format(trx.totalBelanja),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E3A8A),
                                  fontSize: 13,
                                ),
                              ),
                              const Text(
                                'Lihat Detail >',
                                style: TextStyle(fontSize: 10, color: Colors.blue),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
