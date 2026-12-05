import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'push.dart';

const _kKey = 'recent_downloads_v1';
const _kMax = 50;

/// A file the app has saved: PDFs, spreadsheets and so on.
class DownloadItem {
  final String name;
  final String path;
  final DateTime time;
  final int size;
  const DownloadItem(this.name, this.path, this.time, this.size);

  Map<String, dynamic> toJson() => {'n': name, 'p': path, 't': time.millisecondsSinceEpoch, 's': size};
  static DownloadItem? fromJson(dynamic j) {
    try {
      final m = Map<String, dynamic>.from(j as Map);
      return DownloadItem('${m['n']}', '${m['p']}', DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()), (m['s'] as num).toInt());
    } catch (_) {
      return null;
    }
  }
}

/// Newest first. Entries whose file has gone are dropped.
Future<List<DownloadItem>> loadDownloads() async {
  try {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kKey);
    if (raw == null) return [];
    final list = <DownloadItem>[];
    for (final j in (jsonDecode(raw) as List)) {
      final d = DownloadItem.fromJson(j);
      if (d != null && File(d.path).existsSync()) list.add(d);
    }
    return list;
  } catch (_) {
    return [];
  }
}

Future<void> _store(List<DownloadItem> l) async {
  try {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kKey, jsonEncode([for (final d in l) d.toJson()]));
  } catch (_) {}
}

Future<void> removeDownload(DownloadItem d) async {
  try {
    final f = File(d.path);
    if (f.existsSync()) await f.delete();
  } catch (_) {}
  final l = await loadDownloads();
  await _store(l.where((x) => x.path != d.path).toList());
}

/// Used on sign out, so documents about students do not stay on a phone that someone else may use.
Future<void> clearDownloads() async {
  for (final d in await loadDownloads()) {
    try {
      await File(d.path).delete();
    } catch (_) {}
  }
  await _store([]);
}

/// Opens a saved file in whatever app on the phone can show it. Returns an error text, or null when it opened.
Future<String?> openDownload(String path) async {
  try {
    if (!File(path).existsSync()) return 'That file is no longer on this phone.';
    final r = await OpenFilex.open(path);
    if (r.type == ResultType.done) return null;
    if (r.type == ResultType.noAppToOpen) return 'No app on this phone can open this kind of file.';
    return 'The file could not be opened.';
  } catch (_) {
    return 'The file could not be opened.';
  }
}

void _toast(String m, {SnackBarAction? action, int seconds = 4}) {
  scaffoldMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), action: action, duration: Duration(seconds: seconds)));
}

/// Lets the user choose where to save the file (same as before), keeps a copy in the app's own Recent downloads,
/// then shows a message with an Open button. Returns the saved location, or null when the user cancelled.
Future<String?> saveDownload({
  required String dialogTitle,
  required String fileName,
  required List<int> bytes,
  List<String>? allowedExtensions,
}) async {
  final data = Uint8List.fromList(bytes);
  final saved = await FilePicker.platform.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: allowedExtensions,
    bytes: data,
  );
  if (saved == null) return null;
  try {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/downloads');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await File(path).writeAsBytes(data, flush: true);
    final l = await loadDownloads();
    l.insert(0, DownloadItem(fileName, path, DateTime.now(), data.length));
    while (l.length > _kMax) {
      final old = l.removeLast();
      try {
        File(old.path).deleteSync();
      } catch (_) {}
    }
    await _store(l);
    _toast('Saved $fileName',
        seconds: 10,
        action: SnackBarAction(
          label: 'OPEN',
          onPressed: () async {
            final err = await openDownload(path);
            if (err != null) _toast(err);
          },
        ));
  } catch (_) {
    _toast('Saved $fileName');
  }
  return saved;
}
