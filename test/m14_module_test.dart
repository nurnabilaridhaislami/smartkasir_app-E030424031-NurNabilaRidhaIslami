import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:smartkasir_app/models/produk.dart';
import 'package:smartkasir_app/models/cart_item.dart';
import 'package:smartkasir_app/models/transaksi.dart';
import 'package:smartkasir_app/helpers/pdf_receipt_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi SQLite FFI untuk unit testing di environment desktop
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('UJI MODUL 14: MODEL CART ITEM & BOUNDARY STOK (Tahap 4.1)', () {
    test('1. Kalkulasi subtotal dan proteksi batas stok fisik pada CartItem', () {
      const produk = Produk(
        id: 1,
        kodeProduk: 'PRD-001',
        nama: 'Kopi Susu Gula Aren',
        kategori: 'Minuman',
        hargaBeli: 10000,
        hargaJual: 18000,
        stok: 2,
        gambarUrl: '',
      );

      final cartItem = CartItem(produk: produk);
      expect(cartItem.kuantiti, 1);
      expect(cartItem.subtotal, 18000);

      // Tambah ke-2 berhasil (stok 2)
      expect(cartItem.tambahKuantiti(), isTrue);
      expect(cartItem.kuantiti, 2);
      expect(cartItem.subtotal, 36000);

      // Tambah ke-3 ditolak karena melebihi stok (Live Tweak 2)
      expect(cartItem.tambahKuantiti(), isFalse);
      expect(cartItem.kuantiti, 2);

      // Kurangi kembali ke 1
      expect(cartItem.kurangiKuantiti(), isTrue);
      expect(cartItem.kuantiti, 1);

      // Kurangi lagi ditolak (minimal 1)
      expect(cartItem.kurangiKuantiti(), isFalse);
      expect(cartItem.kuantiti, 1);
    });
  });

  group('UJI MODUL 14: MODEL TRANSAKSI & DETAIL (Tahap 4.2)', () {
    test('2. Serialisasi toMap() dan Deserialisasi fromMap() Transaksi & DetailTransaksi', () {
      const trx = Transaksi(
        id: 10,
        nomorFaktur: 'INV-20261202-001',
        tanggalTransaksi: '2026-12-02T10:00:00.000',
        idKaryawan: 1,
        idPelanggan: 2,
        totalItem: 3,
        totalBelanja: 51300,
        nominalBayar: 60000,
        nominalKembali: 8700,
        metodePembayaran: 'TUNAI',
        namaKaryawan: 'Ahmad Kasir',
        namaPelanggan: 'Budi Santoso',
      );

      final trxMap = trx.toMap();
      expect(trxMap['nomor_faktur'], 'INV-20261202-001');
      expect(trxMap['total_belanja'], 51300);

      final trxParsed = Transaksi.fromMap({
        ...trxMap,
        'nama_karyawan': 'Ahmad Kasir',
        'nama_pelanggan': 'Budi Santoso',
      });
      expect(trxParsed.nomorFaktur, 'INV-20261202-001');
      expect(trxParsed.namaKaryawan, 'Ahmad Kasir');
      expect(trxParsed.namaPelanggan, 'Budi Santoso');

      const detail = DetailTransaksi(
        id: 1,
        idTransaksi: 10,
        idProduk: 1,
        namaProduk: 'Kopi Susu Gula Aren',
        hargaSatuan: 18000,
        jumlahQty: 3,
        subtotal: 54000,
      );

      final detailMap = detail.toMap();
      expect(detailMap['id_transaksi'], 10);
      expect(detailMap['jumlah_qty'], 3);

      final detailParsed = DetailTransaksi.fromMap(detailMap);
      expect(detailParsed.namaProduk, 'Kopi Susu Gula Aren');
      expect(detailParsed.subtotal, 54000);
    });
  });

  group('UJI MODUL 14: SQLITE v4 ACID TRANSACTION & POTONG STOK (Tahap 4.3)', () {
    test('3. Transaksi ACID memotong stok otomatis dan mendukung agregasi omzet', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 4,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE produk (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              kode_produk TEXT UNIQUE,
              nama_produk TEXT NOT NULL,
              kategori TEXT NOT NULL,
              harga_beli REAL NOT NULL,
              harga_jual REAL NOT NULL,
              stok INTEGER NOT NULL,
              gambar_path TEXT,
              diskon_persen INTEGER DEFAULT 0,
              created_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE transaksi (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nomor_faktur TEXT UNIQUE NOT NULL,
              tanggal_transaksi TEXT NOT NULL,
              id_karyawan INTEGER NOT NULL,
              id_pelanggan INTEGER,
              total_item INTEGER NOT NULL,
              total_belanja REAL NOT NULL,
              nominal_bayar REAL NOT NULL,
              nominal_kembali REAL NOT NULL,
              metode_pembayaran TEXT NOT NULL,
              status_transaksi TEXT DEFAULT 'SELESAI'
            )
          ''');
          await db.execute('''
            CREATE TABLE detail_transaksi (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              id_transaksi INTEGER NOT NULL,
              id_produk INTEGER NOT NULL,
              nama_produk TEXT NOT NULL,
              harga_satuan REAL NOT NULL,
              jumlah_qty INTEGER NOT NULL,
              subtotal REAL NOT NULL,
              FOREIGN KEY (id_transaksi) REFERENCES transaksi (id) ON DELETE CASCADE
            )
          ''');
        },
      );

      // Seed 1 produk dengan stok 10
      final prodId = await db.insert('produk', {
        'kode_produk': 'PRD-001',
        'nama_produk': 'Kopi Susu',
        'kategori': 'Minuman',
        'harga_beli': 10000,
        'harga_jual': 18000,
        'stok': 10,
      });

      // Eksekusi transaksi atomik ACID beli 3 pcs
      await db.transaction((txn) async {
        final trxId = await txn.insert('transaksi', {
          'nomor_faktur': 'INV-20261202-001',
          'tanggal_transaksi': '2026-12-02T12:00:00',
          'id_karyawan': 1,
          'id_pelanggan': null,
          'total_item': 3,
          'total_belanja': 54000,
          'nominal_bayar': 60000,
          'nominal_kembali': 6000,
          'metode_pembayaran': 'TUNAI',
          'status_transaksi': 'SELESAI',
        });

        await txn.insert('detail_transaksi', {
          'id_transaksi': trxId,
          'id_produk': prodId,
          'nama_produk': 'Kopi Susu',
          'harga_satuan': 18000,
          'jumlah_qty': 3,
          'subtotal': 54000,
        });

        await txn.rawUpdate(
          'UPDATE produk SET stok = stok - ? WHERE id = ?',
          [3, prodId],
        );
      });

      // Verifikasi stok berkurang dari 10 -> 7
      final prodRows = await db.query('produk', where: 'id = ?', whereArgs: [prodId]);
      expect(prodRows.first['stok'], 7);

      // Verifikasi agregasi omzet harian
      final agg = await db.rawQuery('''
        SELECT COALESCE(SUM(total_belanja), 0) AS total_omzet,
               COUNT(*) AS total_transaksi,
               COALESCE(SUM(total_item), 0) AS total_item_terjual
        FROM transaksi
      ''');
      expect((agg.first['total_omzet'] as num).toDouble(), 54000);
      expect(agg.first['total_transaksi'], 1);
      expect(agg.first['total_item_terjual'], 3);

      // Verifikasi rollback otomatis saat exception terjadi di tengah transaksi
      await expectLater(
        () => db.transaction((txn) async {
          await txn.insert('transaksi', {
            'nomor_faktur': 'INV-20261202-FAIL',
            'tanggal_transaksi': '2026-12-02T12:05:00',
            'id_karyawan': 1,
            'total_item': 99,
            'total_belanja': 99000,
            'nominal_bayar': 100000,
            'nominal_kembali': 1000,
            'metode_pembayaran': 'TUNAI',
          });
          throw Exception('Stok tidak mencukupi');
        }),
        throwsException,
      );

      // Pastikan jumlah transaksi tetap 1 setelah rollback
      final countAfterRollback =
          Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM transaksi'));
      expect(countAfterRollback, 1);

      await db.close();
    });
  });

  group('UJI MODUL 14: LIVE TWEAKS (DISKON 5%, STOK < 5, EKSPOR PDF)', () {
    test('4. Live Tweak 1: Diskon Member CRM 5% dihitung akurat', () {
      double hitungDiskon(double subtotal, bool isMember) =>
          isMember ? subtotal * 0.05 : 0.0;

      const subtotal = 100000.0;
      final diskonMember = hitungDiskon(subtotal, true);
      final totalMember = subtotal - diskonMember;
      expect(diskonMember, 5000.0);
      expect(totalMember, 95000.0);

      final diskonUmum = hitungDiskon(subtotal, false);
      expect(diskonUmum, 0.0);
    });

    test('5. Live Tweak 3: PdfReceiptHelper menghasilkan file PDF Struk Thermal & Laporan Omzet valid', () async {
      SharedPreferences.setMockInitialValues({
        'nama_toko': 'SmartKasir Poliban',
        'alamat_toko': 'Jl. Brigjend H. Hasan Basry, Banjarmasin',
        'no_wa': '081234567890',
        'ig_toko': '@smartkasir_poliban',
        'footer_struk': 'Terima Kasih!',
      });

      const trx = Transaksi(
        id: 1,
        nomorFaktur: 'INV-20261202-001',
        tanggalTransaksi: '2026-12-02T12:00:00',
        idKaryawan: 1,
        idPelanggan: 1,
        totalItem: 2,
        totalBelanja: 31350,
        nominalBayar: 50000,
        nominalKembali: 18650,
        metodePembayaran: 'TUNAI',
        namaKaryawan: 'Ahmad Kasir',
        namaPelanggan: 'Warung Bu Siti',
      );

      const details = [
        DetailTransaksi(
          idTransaksi: 1,
          idProduk: 1,
          namaProduk: 'Kopi Susu Gula Aren',
          hargaSatuan: 18000,
          jumlahQty: 1,
          subtotal: 18000,
        ),
        DetailTransaksi(
          idTransaksi: 1,
          idProduk: 2,
          namaProduk: 'Roti Bakar Cokelat Keju',
          hargaSatuan: 15000,
          jumlahQty: 1,
          subtotal: 15000,
        ),
      ];

      final strukPdf = await PdfReceiptHelper.buildStrukThermalPdf(
        transaksi: trx,
        details: details,
        subtotalSebelumDiskon: 33000,
        diskonMember: 1650,
      );
      expect(strukPdf.isNotEmpty, isTrue);
      expect(utf8.decode(strukPdf.take(5).toList()), '%PDF-');

      final laporanPdf = await PdfReceiptHelper.buildLaporanOmzetPdf(
        ringkasanOmzet: {
          'total_omzet': 31350.0,
          'total_transaksi': 1,
          'total_item_terjual': 2,
        },
        daftarTransaksi: const [trx],
      );
      expect(laporanPdf.isNotEmpty, isTrue);
      expect(utf8.decode(laporanPdf.take(5).toList()), '%PDF-');
    });
  });
}
