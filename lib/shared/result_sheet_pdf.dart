import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shallara/shared/report_model.dart';

// Change this to the school's name as it should appear on the sheet.
const schoolName = 'YOUR SCHOOL NAME';

final _teal = PdfColor.fromInt(0xFF00796B);
final _tealLight = PdfColor.fromInt(0xFFE0F2F1);
final _grey = PdfColor.fromInt(0xFF616161);
final _border = PdfColor.fromInt(0xFFBDBDBD);

String _v(dynamic x) => x == null || x.toString().isEmpty ? '-' : x.toString();

Future<Uint8List> buildResultSheet(ReportCard r) async {
  final doc = pw.Document(title: 'Result ${r.customId} ${r.term} ${r.year}');

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.all(28),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: pw.TextStyle(fontSize: 8, color: _grey),
        ),
      ),
      build: (ctx) => [
        _header(r),
        pw.SizedBox(height: 12),
        _studentBlock(r),
        pw.SizedBox(height: 12),
        _resultsTable(r),
        pw.SizedBox(height: 12),
        _summary(r),
        pw.SizedBox(height: 12),
        _remark(r),
        pw.SizedBox(height: 30),
        _signatures(),
      ],
    ),
  );

  return doc.save();
}

// Opens the share sheet, where the user can save the PDF to Downloads or print it.
Future<void> shareResultSheet(ReportCard r) async {
  final bytes = await buildResultSheet(r);
  final file = 'result_${r.customId}_${r.term}_${r.year}'
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
  await Printing.sharePdf(bytes: bytes, filename: '$file.pdf');
}

pw.Widget _header(ReportCard r) => pw.Container(
  width: double.infinity,
  padding: pw.EdgeInsets.all(12),
  decoration: pw.BoxDecoration(
    color: _teal,
    borderRadius: pw.BorderRadius.circular(6),
  ),
  child: pw.Column(
    children: [
      pw.Text(
        schoolName,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 18,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        'STUDENT RESULT SHEET',
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        '${r.term}   |   ${r.year}',
        style: pw.TextStyle(color: PdfColors.white, fontSize: 10),
      ),
    ],
  ),
);

pw.Widget _kv(String k, String v) => pw.Padding(
  padding: pw.EdgeInsets.symmetric(vertical: 2),
  child: pw.Row(
    children: [
      pw.SizedBox(
        width: 80,
        child: pw.Text(k, style: pw.TextStyle(fontSize: 9, color: _grey)),
      ),
      pw.Expanded(
        child: pw.Text(
          v,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
      ),
    ],
  ),
);

pw.Widget _studentBlock(ReportCard r) {
  final a = r.attendance;
  return pw.Container(
    padding: pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _border, width: 0.5),
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            children: [
              _kv('Name', r.studentName),
              _kv('Login ID', r.customId),
              _kv('Grade', r.grade),
            ],
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            children: [
              _kv('Class', r.className.isEmpty ? '-' : r.className),
              _kv(
                'Attendance',
                '${a.percent}%  (P ${a.present}, A ${a.absent}, L ${a.late})',
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Widget _resultsTable(ReportCard r) {
  if (r.subjects.isEmpty) {
    return pw.Text(
      'No approved results for this term.',
      style: pw.TextStyle(fontSize: 10),
    );
  }

  final headers = [
    'Subject',
    'CW\n/10',
    'HW\n/10',
    'T1\n/10',
    'T2\n/10',
    'Exam\n/60',
    'Total\n/100',
    'Grade',
    'Class\navg',
    "Teacher's\nremark",
  ];

  final data = <List<String>>[
    for (final s in r.subjects)
      [
        s.teacher.isEmpty ? s.subject : '${s.subject}\n${s.teacher}',
        _v(s.scores['classwork']),
        _v(s.scores['homework']),
        _v(s.scores['test1']),
        _v(s.scores['test2']),
        _v(s.scores['exam']),
        _v(s.scores['total']),
        _v(s.scores['grade']),
        fmtAvg(s.classAverage),
        _v(s.scores['comment']),
      ],
  ];

  return pw.Table.fromTextArray(
    headers: headers,
    data: data,
    headerStyle: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold),
    cellStyle: pw.TextStyle(fontSize: 7.5),
    headerDecoration: pw.BoxDecoration(color: _tealLight),
    cellAlignment: pw.Alignment.center,
    cellAlignments: {
      0: pw.Alignment.centerLeft,
      9: pw.Alignment.centerLeft,
    },
    border: pw.TableBorder.all(color: _border, width: 0.5),
    columnWidths: {
      0: pw.FlexColumnWidth(2.6),
      9: pw.FlexColumnWidth(2.4),
    },
  );
}

pw.Widget _statRow(String label, String value) => pw.Padding(
  padding: pw.EdgeInsets.symmetric(vertical: 2),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(label, style: pw.TextStyle(fontSize: 9, color: _grey)),
      pw.Text(
        value,
        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
      ),
    ],
  ),
);

pw.Widget _summary(ReportCard r) => pw.Container(
  padding: pw.EdgeInsets.all(10),
  decoration: pw.BoxDecoration(
    color: _tealLight,
    borderRadius: pw.BorderRadius.circular(4),
  ),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          children: [
            _statRow('Overall average', fmtAvg(r.average)),
            _statRow('Class average', fmtAvg(r.classAverage)),
            _statRow('Class position', posText(r.classPosition, r.classSize)),
          ],
        ),
      ),
      pw.Expanded(
        child: pw.Column(
          children: [
            _statRow('Grade average', fmtAvg(r.gradeAverage)),
            _statRow('Grade position', posText(r.gradePosition, r.gradeSize)),
          ],
        ),
      ),
    ],
  ),
);

pw.Widget _remark(ReportCard r) => pw.Container(
  width: double.infinity,
  padding: pw.EdgeInsets.all(10),
  decoration: pw.BoxDecoration(
    border: pw.Border.all(color: _border, width: 0.5),
    borderRadius: pw.BorderRadius.circular(4),
  ),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        "Class teacher's remark",
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: pw.FontWeight.bold,
          color: _teal,
        ),
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        r.remark.isEmpty ? ' ' : r.remark,
        style: pw.TextStyle(fontSize: 10),
      ),
      pw.SizedBox(height: 40),
    ],
  ),
);

pw.Widget _sig(String label) => pw.Column(
  children: [
    pw.Container(
      width: 140,
      height: 24,
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _grey, width: 0.6),
        ),
      ),
    ),
    pw.SizedBox(height: 4),
    pw.Text(label, style: pw.TextStyle(fontSize: 8, color: _grey)),
  ],
);

pw.Widget _signatures() => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  children: [
    _sig("Class teacher's signature"),
    _sig("Principal's signature"),
    _sig('Date'),
  ],
);