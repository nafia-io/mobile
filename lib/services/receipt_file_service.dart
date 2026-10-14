import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/tax_receipt.dart';
import 'api_service.dart';

/// Gets a receipt's PDF onto the phone and into the share sheet (Save to Files, Mail, Print…).
///
/// The server keeps the one stored original and mints a short-lived link per request; this class
/// fetches that link, writes the bytes to the temporary directory under the receipt's own name,
/// and hands the file to the platform. Nothing about the file is kept in the app.
class ReceiptFileService {
  const ReceiptFileService();

  Future<TaxReceiptDownload> link(String receiptId) => ReceiptsApi.fetchTaxReceiptDownload(receiptId);

  Future<List<int>> fetch(String url) => ReceiptsApi.fetchSignedFile(url);

  Future<Directory> tempDirectory() => getTemporaryDirectory();

  Future<void> share(File file, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: subject,
      ),
    );
  }

  /// Downloads [receipt] and opens the share sheet. Returns the saved file.
  Future<File> download(TaxReceipt receipt) => downloadById(receipt.id, serial: receipt.serial);

  /// The same by id, for a place that knows a receipt only as the one its donation carries.
  Future<File> downloadById(String receiptId, {required String serial}) async {
    final receipt = (id: receiptId, serial: serial);
    final link = await this.link(receipt.id);
    final bytes = await fetch(link.url);
    final dir = await tempDirectory();
    // The name came from our server; keep to a safe file name anyway.
    final safe = link.filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File('${dir.path}/$safe');
    // A receipt is tens of kilobytes: written in one step, there is nothing to stream or await.
    file.writeAsBytesSync(bytes, flush: true);
    await share(file, subject: 'Tax receipt ${receipt.serial}');
    return file;
  }
}

final receiptFileServiceProvider = Provider<ReceiptFileService>((_) => const ReceiptFileService());
