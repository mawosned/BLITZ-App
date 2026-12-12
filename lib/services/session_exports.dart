import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:file_saver/file_saver.dart';
import 'file_export_delivery.dart';
import '../models/demo_store.dart';

class SessionExportService {
  SessionExportService._();

  static const columns = [
    'Datum', 'Uhrzeit', 'Wallbox', 'Nutzer', 'RFID',
    'Dauer (Minuten)', 'Energie (kWh)', 'Kosten (EUR)',
  ];

  static String _date(DateTime value) =>
    value.day.toString().padLeft(2, '0') + '.' +
    value.month.toString().padLeft(2, '0') + '.' + value.year.toString();

  static String _time(DateTime value) =>
    value.hour.toString().padLeft(2, '0') + ':' +
    value.minute.toString().padLeft(2, '0');

  static String _csvCell(String content) {
    // Prevent spreadsheet formula execution for untrusted user labels and tags.
    final safe = RegExp(r'^[=+@\-]').hasMatch(content.trimLeft())
      ? "'" + content : content;
    return '"' + safe.replaceAll('"', '""')
        .replaceAll('\n', ' ').replaceAll('\r', ' ') + '"';
  }

  static List<List<Object>> rows(List<BlitzSession> sessions,
      BlitzDemoStore store) => [
    for (final s in sessions)
      [
        _date(s.date), _time(s.date),
        store.visibleChargers.where((c) => c.id == s.chargerId).isEmpty
          ? s.chargerId : store.visibleChargers.firstWhere((c) => c.id == s.chargerId).name,
        s.user, s.tag, s.durationMinutes,
        s.kwh, double.parse((s.kwh * store.tariff).toStringAsFixed(2)),
      ],
  ];

  static Future<bool> csv(List<BlitzSession> sessions, BlitzDemoStore store) async {
    final output = StringBuffer('\uFEFF');
    output.write(columns.map(_csvCell).join(';') + '\r\n');
    for (final fields in rows(sessions, store)) {
      final sanitized = fields.map((field) {
        if (field is num) {
          return _csvCell(field.toString().replaceAll('.', ','));
        }
        return _csvCell(field.toString());
      });
      output.write(sanitized.join(';') + '\r\n');
    }
    final bytes = Uint8List.fromList(utf8.encode(output.toString()));
    return FileExportDelivery.save(
      name: 'BLITZ_Ladeverlauf', bytes: bytes,
      extension: 'csv', mimeType: MimeType.csv);
  }

  static Future<bool> xlsx(List<BlitzSession> sessions, BlitzDemoStore store) async {
    final workbook = Excel.createExcel();
    final sheet = workbook['Ladevorgänge'];
    sheet.appendRow(columns.map((text) => TextCellValue(text)).toList());
    for (final values in rows(sessions, store)) {
      sheet.appendRow(values.map<CellValue>((field) {
        if (field is int) return IntCellValue(field);
        if (field is double) return DoubleCellValue(field);
        return TextCellValue(field.toString());
      }).toList());
    }
    final content = workbook.save();
    if (content == null) throw StateError('Unable to encode XLSX workbook');
    return FileExportDelivery.save(
      name: 'BLITZ_Ladeverlauf', bytes: Uint8List.fromList(content),
      extension: 'xlsx', mimeType: MimeType.microsoftExcel);
  }
}
