import 'dart:convert';
import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'file_export_delivery.dart';
import '../models/demo_store.dart';

/// Export only the RFID permissions visible on the selected charger.
/// These are demo records. Real exports must be authorized server-side.
class RfidExportService {
  RfidExportService._();

  static const columns = [
    'Wallbox', 'RFID-UID', 'Kartenname', 'Nutzername', 'Typ', 'Aktiv',
  ];

  static List<List<String>> rows(
    List<BlitzRfid> cards, BlitzDemoStore store,
  ) => [
    for (final card in cards)
      [
        store.chargers.firstWhere((c) => c.id == card.chargePointId,
          orElse: () => store.chargers.first).name,
        card.uid, card.name, card.user, card.kind,
        card.enabled ? 'Ja' : 'Nein',
      ],
  ];

  static String _safe(String cell) {
    // Spreadsheet clients can execute untrusted text prefixed with operators.
    final normalized = cell.trimLeft();
    final escaped = normalized.startsWith('=') ||
        normalized.startsWith('+') ||
        normalized.startsWith('-') ||
        normalized.startsWith('@') ? "'$cell" : cell;
    return '"' + escaped.replaceAll('"', '""').replaceAll('\n', ' ') + '"';
  }

  static String csvText(List<BlitzRfid> cards, BlitzDemoStore store) {
    final output = StringBuffer('\uFEFF');
    output.writeln(columns.map(_safe).join(';'));
    for (final row in rows(cards, store)) {
      output.writeln(row.map(_safe).join(';'));
    }
    return output.toString();
  }

  static Future<bool> csv(List<BlitzRfid> cards, BlitzDemoStore store) async {
    final bytes = Uint8List.fromList(utf8.encode(csvText(cards, store)));
    return FileExportDelivery.save(
      name: 'BLITZ_RFID_Nutzer',
      bytes: bytes,
      extension: 'csv',
      mimeType: MimeType.csv,
    );
  }
}
