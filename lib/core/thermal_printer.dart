import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Prints straight to a 58 mm Bluetooth receipt printer (ESC/POS, for example the Bisofice XGR-POS581 / MPT-II).
/// The receipt is the same PDF the server makes, turned into a picture 384 dots wide (48 mm at 203 dpi) and sent in small pieces.
class ThermalPrinter {
  static const int dots = 384; // printable width: 48 mm at 203 dpi
  static const _kMac = 'bt_printer_mac';
  static const _kName = 'bt_printer_name';
  static const _kDark = 'bt_printer_dark';
  static const _kPace = 'bt_printer_pace3';

  /// The printer chosen in Settings, or null.
  static Future<({String mac, String name})?> saved() async {
    try {
      final p = await SharedPreferences.getInstance();
      final mac = p.getString(_kMac);
      if (mac == null || mac.isEmpty) return null;
      return (mac: mac, name: p.getString(_kName) ?? mac);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String mac, String name) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kMac, mac);
    await p.setString(_kName, name);
  }

  static Future<void> forget() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kMac);
    await p.remove(_kName);
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
  }

  /// 90 to 220. A higher number prints darker.
  static Future<int> darkness() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getInt(_kDark) ?? 160).clamp(90, 220).toInt();
    } catch (_) {
      return 160;
    }
  }

  static Future<void> setDarkness(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kDark, v.clamp(90, 220).toInt());
  }

  /// Pause in milliseconds after each small block of data. 10 to 90. Higher is slower but safer.
  static Future<int> pace() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getInt(_kPace) ?? 60).clamp(10, 90).toInt();
    } catch (_) {
      return 60;
    }
  }

  static Future<void> setPace(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kPace, v.clamp(10, 90).toInt());
  }

  /// Asks for the Bluetooth permission (Android 12 and newer). Returns an error text, or null when all is well.
  static Future<String?> check() async {
    try {
      if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
        await Permission.bluetoothConnect.request();
        if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
          return 'Bluetooth permission is off. Allow "Nearby devices" for Recordly in your phone settings.';
        }
      }
      if (!await PrintBluetoothThermal.bluetoothEnabled) return 'Bluetooth is off. Turn it on and try again.';
    } catch (_) {
      return 'Bluetooth could not be checked on this phone.';
    }
    return null;
  }

  /// Printers already paired in the phone's Bluetooth settings.
  static Future<List<({String name, String mac})>> paired() async {
    final list = await PrintBluetoothThermal.pairedBluetooths;
    return [for (final b in list) (name: b.name, mac: b.macAdress)];
  }

  static Future<bool> _connect(String mac) async {
    try {
      if (await PrintBluetoothThermal.connectionStatus) return true;
    } catch (_) {}
    try {
      return await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    } catch (_) {
      return false;
    }
  }

  /// Writes one complete ESC/POS command in a single write (never cut a picture command into pieces:
  /// each write can add its own extra byte on the way, which shifts the picture and garbles the print).
  /// Then it waits about as long as the printer needs to print it. [pace] is the Sending speed setting (higher is slower).
  static Future<bool> _write(List<int> data, int pace) async {
    // The plugin only understands a plain List<int>; a Uint8List makes its Android side fail.
    if (!await PrintBluetoothThermal.writeBytes(List<int>.from(data))) return false;
    await Future<void>.delayed(Duration(milliseconds: 40 + data.length * pace ~/ 1200));
    return true;
  }

  /// Sends ESC/POS bands. If the connection drops, it reconnects and carries on from the band that failed
  /// (it does not start the receipt again). Returns an error text, or null.
  static Future<String?> _send(String mac, List<List<int>> pieces) async {
    final delayMs = await pace();
    var next = 0;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!await _connect(mac)) {
        try {
          await PrintBluetoothThermal.disconnect;
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (attempt == 2) {
          return 'Could not connect to the printer. Make sure it is on, charged, close to the phone, and not connected to another app.';
        }
        continue;
      }
      var ok = true;
      while (next < pieces.length) {
        ok = await _write(pieces[next], delayMs);
        if (!ok) break;
        if (next == 0) await Future<void>.delayed(const Duration(milliseconds: 300)); // let the printer finish resetting
        next++;
      }
      if (ok) {
        await Future<void>.delayed(const Duration(milliseconds: 400)); // let the last lines print before the app moves on
        return null;
      }
      try {
        await PrintBluetoothThermal.disconnect; // stale connection: reconnect and continue
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    return 'The printer stopped while printing (part ${next + 1} of ${pieces.length}). Check that it is charged and has paper, then try again.';
  }

  /// Prints every page of a PDF. [pdf] are the PDF bytes. Returns an error text, or null when it printed.
  static Future<String?> printPdf(Uint8List pdf) async {
    final perm = await check();
    if (perm != null) return perm;
    final sel = await saved();
    if (sel == null) return 'No printer chosen yet.';
    final dark = await darkness();
    final pieces = <List<int>>[
      [0x1B, 0x40, 0x1B, 0x33, 0x00], // reset the printer, line spacing 0 (so no gap can appear between bands)
    ];
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openData(pdf);
      for (var i = 1; i <= doc.pagesCount; i++) {
        final page = await doc.getPage(i);
        try {
          final r = await page.render(width: page.width * 4, height: page.height * 4, format: PdfPageImageFormat.png, backgroundColor: '#FFFFFF');
          if (r == null) continue;
          final codec = await ui.instantiateImageCodec(r.bytes);
          final frame = await codec.getNextFrame();
          final fitted = await _fit(frame.image);
          if (fitted != null) pieces.addAll(await _raster(fitted, dark));
        } finally {
          await page.close();
        }
      }
    } catch (_) {
      return 'The receipt could not be prepared for the printer.';
    } finally {
      await doc?.close();
    }
    if (pieces.length < 2) return 'Nothing to print.';
    pieces.add([0x1B, 0x4A, 80]); // feed 80 dots (10 mm) so the receipt clears the tear bar
    return _send(sel.mac, pieces);
  }

  /// A short test page.
  static Future<String?> printTest() async {
    final perm = await check();
    if (perm != null) return perm;
    final sel = await saved();
    if (sel == null) return 'No printer chosen yet.';
    final dark = await darkness();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, dots.toDouble(), 230), Paint()..color = Colors.white);
    void line(String t, double y, double size, FontWeight w) {
      final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(color: Colors.black, fontSize: size, fontWeight: w)), textDirection: TextDirection.ltr, textAlign: TextAlign.center)
        ..layout(maxWidth: dots.toDouble());
      tp.paint(c, Offset((dots - tp.width) / 2, y));
    }
    line('Recordly', 8, 34, FontWeight.w800);
    line('Printer test', 56, 24, FontWeight.w600);
    line('Fee paid: \u20A6 25,000.00', 100, 24, FontWeight.w600);
    c.drawRect(const Rect.fromLTWH(0, 150, 384, 3), Paint()..color = Colors.black);
    line('If you can read this,', 162, 20, FontWeight.w500);
    line('your printer is ready.', 190, 20, FontWeight.w500);
    final img = await rec.endRecording().toImage(dots, 230);
    final pieces = <List<int>>[
      [0x1B, 0x40, 0x1B, 0x33, 0x00],
      ...await _raster(img, dark),
      [0x1B, 0x4A, 80],
    ];
    return _send(sel.mac, pieces);
  }

  /// Crops the empty margin and scales the page to the printer width.
  static Future<ui.Image?> _fit(ui.Image src) async {
    final bd = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return null;
    final w = src.width, h = src.height;
    final px = bd.buffer.asUint8List();
    var minX = w, maxX = -1, minY = h, maxY = -1;
    for (var y = 0; y < h; y++) {
      final row = y * w * 4;
      for (var x = 0; x < w; x++) {
        final o = row + x * 4;
        if (px[o + 3] > 0 && (px[o] + px[o + 1] + px[o + 2]) ~/ 3 < 200) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return null; // blank page
    const pad = 6;
    final cx0 = (minX - pad).clamp(0, w - 1).toInt();
    final cx1 = (maxX + pad).clamp(0, w - 1).toInt();
    final cy0 = (minY - pad).clamp(0, h - 1).toInt();
    final cy1 = (maxY + pad).clamp(0, h - 1).toInt();
    final cw = cx1 - cx0 + 1, ch = cy1 - cy0 + 1;
    var scale = dots / cw;
    if (scale > 1.3) scale = 1.3;
    final dw = (cw * scale).round().clamp(1, dots).toInt();
    final dh = (ch * scale).round().clamp(1, 20000).toInt();
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, dots.toDouble(), dh.toDouble()), Paint()..color = Colors.white);
    c.drawImageRect(
      src,
      Rect.fromLTWH(cx0.toDouble(), cy0.toDouble(), cw.toDouble(), ch.toDouble()),
      Rect.fromLTWH(((dots - dw) / 2).floorToDouble(), 0, dw.toDouble(), dh.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    return rec.endRecording().toImage(dots, dh);
  }

  /// One-bit picture in ESC/POS "GS v 0" bands of 120 rows (each band is one complete command sent in one write).
  static Future<List<List<int>>> _raster(ui.Image img, int threshold) async {
    final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return const [];
    final w = img.width, h = img.height;
    final px = bd.buffer.asUint8List();
    final bytesPerRow = (w + 7) ~/ 8;
    final out = <List<int>>[];
    const band = 120;
    for (var y0 = 0; y0 < h; y0 += band) {
      final rows = (y0 + band <= h) ? band : h - y0;
      final data = Uint8List(8 + rows * bytesPerRow);
      data[0] = 0x1D;
      data[1] = 0x76;
      data[2] = 0x30;
      data[3] = 0;
      data[4] = bytesPerRow & 0xFF;
      data[5] = (bytesPerRow >> 8) & 0xFF;
      data[6] = rows & 0xFF;
      data[7] = (rows >> 8) & 0xFF;
      for (var r = 0; r < rows; r++) {
        final rowStart = (y0 + r) * w * 4;
        for (var x = 0; x < w; x++) {
          final o = rowStart + x * 4;
          final a = px[o + 3];
          final lum = a == 0 ? 255 : (px[o] * 299 + px[o + 1] * 587 + px[o + 2] * 114) ~/ 1000;
          if (lum < threshold) data[8 + r * bytesPerRow + (x >> 3)] |= (0x80 >> (x & 7));
        }
      }
      out.add(data);
    }
    return out;
  }
}
