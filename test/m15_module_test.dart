import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:smartkasir_app/helpers/thermal_receipt_helper.dart';
import 'package:smartkasir_app/models/transaksi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi SQLite FFI untuk unit testing di environment desktop
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('UJI MODUL 15: THERMAL RECEIPT HELPER & BASE64 IMAGE (Tahap 4.1)', () {
    test('1. Generator Struk Thermal 58mm (32 karakter) & Slogan Promo (Live Tweak 2)', () {
      const trx = Transaksi(
        id: 1,
        nomorFaktur: 'INV-20261204-001',
        tanggalTransaksi: '2026-12-04T10:30:00',
        idKaryawan: 1,
        totalItem: 2,
        totalBelanja: 33000,
        nominalBayar: 50000,
        nominalKembali: 17000,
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
          namaProduk: 'Roti Bakar Cokelat',
          hargaSatuan: 15000,
          jumlahQty: 1,
          subtotal: 15000,
        ),
      ];

      final teksStruk = ThermalReceiptHelper.generateThermalText58mm(
        transaksi: trx,
        details: details,
        profilToko: const {
          'nama_toko': 'SmartKasir Poliban',
          'alamat_toko': 'Jl. Brigjend H. Hasan Basry',
          'no_wa': '081234567890',
          'footer_struk': 'Terima Kasih!',
        },
      );

      expect(teksStruk, contains('SMARTKASIR POLIBAN'));
      expect(teksStruk, contains('PROMO MEMBER CRM DISKON 5%!'));
      expect(teksStruk, contains('INV-20261204-001'));
      expect(teksStruk, contains('Kopi Susu Gula Aren'));
      expect(teksStruk, contains('*** LUNAS & SAH ***'));
    });

    test('2. Generator Laporan Rekap Penjualan format CSV', () {
      const listTrx = [
        Transaksi(
          id: 1,
          nomorFaktur: 'INV-20261204-001',
          tanggalTransaksi: '2026-12-04T10:30:00',
          idKaryawan: 1,
          totalItem: 2,
          totalBelanja: 33000,
          nominalBayar: 50000,
          nominalKembali: 17000,
          metodePembayaran: 'TUNAI',
          namaKaryawan: 'Ahmad Kasir',
          namaPelanggan: 'Budi Santoso',
        ),
      ];

      final csv = ThermalReceiptHelper.generateCsvReport(listTrx);
      expect(csv, contains('Nomor Faktur,Tanggal Transaksi,Kasir'));
      expect(csv, contains('INV-20261204-001,2026-12-04T10:30:00,Ahmad Kasir,Budi Santoso,TUNAI,2,33000,50000,17000'));
    });

    testWidgets('3. Renderer buildProductImage mendukung Base64 Data URI dan fallback kosong', (tester) async {
      // 1x1 transparent PNG in base64
      final tinyPngB64 = base64Encode([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ThermalReceiptHelper.buildProductImage('data:image/png;base64,$tinyPngB64', height: 50, width: 50),
                ThermalReceiptHelper.buildProductImage('', height: 50, width: 50),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    });
  });

  group('UJI MODUL 15: ANALITIK TOP PRODUK TERLARIS SQL GROUP BY (Tahap 4.2 & Live Tweak 1)', () {
    test('4. Kueri GROUP BY & Filter Tanggal Hari Ini mengembalikan peringkat terlaris', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 4,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE transaksi (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nomor_faktur TEXT UNIQUE NOT NULL,
              tanggal_transaksi TEXT NOT NULL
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
              subtotal REAL NOT NULL
            )
          ''');
        },
      );

      final now = DateTime.now();
      final todayPrefix =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final idToday = await db.insert('transaksi', {
        'nomor_faktur': 'INV-TODAY-001',
        'tanggal_transaksi': '${todayPrefix}T10:00:00',
      });
      final idOld = await db.insert('transaksi', {
        'nomor_faktur': 'INV-OLD-001',
        'tanggal_transaksi': '2025-01-01T10:00:00',
      });

      await db.insert('detail_transaksi', {
        'id_transaksi': idToday,
        'id_produk': 1,
        'nama_produk': 'Kopi Susu',
        'harga_satuan': 18000,
        'jumlah_qty': 5,
        'subtotal': 90000,
      });
      await db.insert('detail_transaksi', {
        'id_transaksi': idOld,
        'id_produk': 2,
        'nama_produk': 'Roti Lama',
        'harga_satuan': 15000,
        'jumlah_qty': 20,
        'subtotal': 300000,
      });

      final topToday = await db.rawQuery('''
        SELECT dt.id_produk, dt.nama_produk, COALESCE(SUM(dt.jumlah_qty), 0) AS total_qty
        FROM detail_transaksi dt
        INNER JOIN transaksi t ON dt.id_transaksi = t.id
        WHERE t.tanggal_transaksi LIKE ?
        GROUP BY dt.id_produk, dt.nama_produk
        ORDER BY total_qty DESC
        LIMIT 5
      ''', ['$todayPrefix%']);

      expect(topToday.length, 1);
      expect(topToday.first['nama_produk'], 'Kopi Susu');
      expect(topToday.first['total_qty'], 5);

      await db.close();
    });
  });
}
