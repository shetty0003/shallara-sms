import 'package:flutter/material.dart';
import 'package:shallara/shared/report_model.dart';
import 'package:shallara/shared/result_sheet_pdf.dart';

class ReportCardView extends StatefulWidget {
  final ReportCard report;
  final bool showStatus;

  const ReportCardView({super.key, required this.report, this.showStatus = false});

  @override
  State<ReportCardView> createState() => _ReportCardViewState();
}

class _ReportCardViewState extends State<ReportCardView> {
  bool _making = false;

  Future<void> _download() async {
    setState(() => _making = true);
    try {
      await shareResultSheet(widget.report);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create the PDF: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _making = false);
    }
  }

  static String _v(dynamic v) => v == null || v.toString().isEmpty ? '-' : v.toString();

  static Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
    ),
  );

  static Widget _tile(String label, String value) => Container(
    width: 150,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.teal.shade50,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    ),
  );

  static const _columns = [
    'Subject',
    'CW /10',
    'HW /10',
    'T1 /10',
    'T2 /10',
    'Exam /60',
    'Total /100',
    'Grade',
    'Class avg',
    'Remark',
  ];

  Widget _resultsTable(ReportCard r) {
    if (r.subjects.isEmpty) {
      return const Text('No approved results for this term yet.');
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStatePropertyAll(Colors.teal.shade50),
        columnSpacing: 14,
        columns: [for (final c in _columns) DataColumn(label: Text(c))],
        rows: [
          for (final s in r.subjects)
            DataRow(cells: [
              DataCell(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.subject,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (s.teacher.isNotEmpty)
                      Text(
                        s.teacher,
                        style: const TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                  ],
                ),
              ),
              DataCell(Text(_v(s.scores['classwork']))),
              DataCell(Text(_v(s.scores['homework']))),
              DataCell(Text(_v(s.scores['test1']))),
              DataCell(Text(_v(s.scores['test2']))),
              DataCell(Text(_v(s.scores['exam']))),
              DataCell(Text(
                _v(s.scores['total']),
                style: const TextStyle(fontWeight: FontWeight.bold),
              )),
              DataCell(Text(_v(s.scores['grade']))),
              DataCell(Text(fmtAvg(s.classAverage))),
              DataCell(ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(_v(s.scores['comment'])),
              )),
            ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final a = r.attendance;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.studentName.isEmpty ? 'Student' : r.studentName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${r.customId}  •  ${r.grade}'
                      '${r.className.isEmpty ? '' : '  •  ${r.className}'}',
                ),
                Text(
                  '${r.term}, ${r.year}',
                  style: const TextStyle(color: Colors.black54),
                ),
                if (widget.showStatus) ...[
                  const SizedBox(height: 8),
                  Text(
                    r.published ? 'Published' : 'Draft',
                    style: TextStyle(
                      color: r.published ? Colors.green : Colors.orange,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        _section('Results'),
        _resultsTable(r),
        _section('Summary'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _tile('Overall average', fmtAvg(r.average)),
            _tile('Class average', fmtAvg(r.classAverage)),
            _tile('Class position', posText(r.classPosition, r.classSize)),
            _tile('Grade average', fmtAvg(r.gradeAverage)),
            _tile('Grade position', posText(r.gradePosition, r.gradeSize)),
            _tile('Attendance', '${a.percent}%'),
          ],
        ),
        _section("Class teacher's remark"),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(r.remark.isEmpty ? 'No remark yet.' : r.remark),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _making ? null : _download,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
            ),
            icon: _making
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
                : const Icon(Icons.download),
            label: Text(_making ? 'Preparing...' : 'Download result sheet (A4 PDF)'),
          ),
        ),
      ],
    );
  }
}