import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:file_saver/file_saver.dart';
import 'file_export_delivery.dart';
import '../models/demo_store.dart';

/// Human-readable report for the same filtered sessions as CSV/XLSX.
/// In demo mode this is NOT evidence of metered/eichrechtskonforme charging.
class ChargingPdfReport {
  ChargingPdfReport._();

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  static String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  static String _number(num n, [int places = 2]) =>
      n.toStringAsFixed(places).replaceAll('.', ',');

  static Future<bool> export(List<BlitzSession> sessions, BlitzDemoStore store) async {
    final pdf = pw.Document(title: 'BLITZ Ladebericht', author: 'BLITZ / Walectra');
    final source = List<BlitzSession>.from(sessions)
      ..sort((a, b) => a.date.compareTo(b.date));
    final total = source.fold<double>(0, (sum, item) => sum + item.kwh);
    final minutes = source.fold<int>(0, (sum, item) => sum + item.durationMinutes);
    final cost = total * store.tariff;
    final start = source.isEmpty ? null : source.first.date;
    final end = source.isEmpty ? null : source.last.date;
    // Use exactly the brand asset already used in the Flutter UI.
    final svg = (await rootBundle.loadString('assets/branding/blitz_logo.svg'))
        .replaceAll('fill="#fff"', 'fill="#132A2B"');
    const mint = PdfColor.fromInt(0xFF079D85);
    const navy = PdfColor.fromInt(0xFF132A2B);
    const slate = PdfColor.fromInt(0xFF61757A);
    const pale = PdfColor.fromInt(0xFFE9F7F2);

    pw.Widget metric(String name, String value) => pw.Container(
      padding: const pw.EdgeInsets.all(11),
      decoration: pw.BoxDecoration(color: pale,
        borderRadius: pw.BorderRadius.circular(8)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(name, style: const pw.TextStyle(fontSize: 8, color: slate)),
          pw.SizedBox(height: 5),
          pw.Text(value, style: pw.TextStyle(fontSize: 17,
            fontWeight: pw.FontWeight.bold, color: navy)),
        ]),
    );

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(38, 36, 38, 52),
      header: (ctx) => pw.Column(children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.SizedBox(width: 106, height: 40,
              child: pw.SvgImage(svg: svg)),
            pw.Text('LADEBERICHT', style: pw.TextStyle(
              color: navy, fontSize: 16, fontWeight: pw.FontWeight.bold,
              letterSpacing: 2)),
          ]),
        pw.SizedBox(height: 13),
        pw.Container(height: 2, color: mint),
        pw.SizedBox(height: 16),
      ]),
      footer: (ctx) => pw.Column(children: [
        pw.Divider(color: PdfColors.grey300),
        pw.Text(
          'WALECTRA | Mayer & Obeser GbR | Falteräcker 14B | 85250 Altomünster | Deutschland',
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 8, color: slate)),
        pw.SizedBox(height: 3),
        pw.Text(
          'Tel. +49 (0)151 64403213 | info@walectra.de | www.walectra.de',
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 8, color: slate)),
        pw.SizedBox(height: 4),
        pw.Text('Seite ${ctx.pageNumber} / ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 7, color: slate)),
      ]),
      build: (ctx) => [
        pw.Text('Übersicht der Ladevorgänge', style: pw.TextStyle(
          fontSize: 18, fontWeight: pw.FontWeight.bold, color: navy)),
        pw.SizedBox(height: 7),
        pw.Text(start == null ? 'Keine Ladevorgänge im ausgewählten Filter'
          : 'Erster Vorgang: ${_date(start)}   |   Letzter Vorgang: ${_date(end!)}',
          style: const pw.TextStyle(fontSize: 10, color: slate)),
        pw.SizedBox(height: 15),
        pw.Row(children: [
          pw.Expanded(child: metric('Ladevorgänge', '${source.length}')),
          pw.SizedBox(width: 7),
          pw.Expanded(child: metric('Geladene Energie', '${_number(total)} kWh')),
          pw.SizedBox(width: 7),
          pw.Expanded(child: metric('Rechnerische Kosten', '${_number(cost)} EUR')),
        ]),
        pw.SizedBox(height: 12),
        pw.Text('Gesamtladezeit: ${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')} min'
          '     |     Hinterlegter Stromtarif: ${_number(store.tariff)} EUR/kWh',
          style: const pw.TextStyle(fontSize: 9, color: slate)),
        pw.SizedBox(height: 18),
        pw.Text('Einzelaufstellung', style: pw.TextStyle(
          fontSize: 12, fontWeight: pw.FontWeight.bold, color: navy)),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: ['Datum / Start', 'Wallbox', 'Nutzer / RFID',
            'Dauer', 'kWh', 'EUR'],
          data: [
            for (final s in source)
              [
                '${_date(s.date)}\n${_time(s.date)}',
                store.visibleChargers.where((c) => c.id == s.chargerId).isEmpty
                  ? s.chargerId : store.visibleChargers.firstWhere((c) => c.id == s.chargerId).name,
                '${s.user}\n${s.tag.isEmpty ? "ohne RFID" : s.tag}',
                '${s.durationMinutes} min',
                _number(s.kwh, 3),
                _number(s.kwh * store.tariff),
              ],
          ],
          headerDecoration: const pw.BoxDecoration(color: navy),
          headerStyle: pw.TextStyle(fontSize: 8, color: PdfColors.white,
            fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 8, color: navy),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          headerPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          oddRowDecoration: const pw.BoxDecoration(color: pale),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.35),
            1: const pw.FlexColumnWidth(1.2),
            2: const pw.FlexColumnWidth(1.8),
            3: const pw.FlexColumnWidth(.8),
            4: const pw.FlexColumnWidth(.75),
            5: const pw.FlexColumnWidth(.75),
          },
        ),
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Hinweise', style: pw.TextStyle(
                fontSize: 9, fontWeight: pw.FontWeight.bold, color: navy)),
              pw.SizedBox(height: 5),
              pw.Text(
                'Dieser Bericht wurde aus den in BLITZ ausgewählten Ladevorgängen erzeugt. '
                'Kosten basieren auf dem in der App hinterlegten Strompreis; '
                'sie stellen keine Zahlungs- oder Arbeitgeberfreigabe dar.',
                style: const pw.TextStyle(fontSize: 8.5, color: slate)),
              pw.SizedBox(height: 5),
              pw.Text(
                store.offlineMode
                  ? 'OFFLINE-ARCHIV: Nur zuvor mit ChargeVisor synchronisierte abgeschlossene Sessions. Keine lokalen Wallbox-Sessions; kein geeichter Messnachweis.'
                : store.liveMode
                  ? 'LIVE / TESTSYSTEM: Ladedaten vom OCPP-Backend. Kein geeichter Messnachweis und keine Rechnung.'
                  : 'DEMO: Alle enthaltenen Ladedaten sind simuliert. Kein geeichter Messnachweis und keine Rechnung.',
                style: pw.TextStyle(fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold, color: navy)),
            ]),
        ),
      ],
    ));
    final data = await pdf.save();
    return FileExportDelivery.save(name: 'BLITZ_Ladebericht',
      bytes: data, extension: 'pdf', mimeType: MimeType.pdf);
  }
}
