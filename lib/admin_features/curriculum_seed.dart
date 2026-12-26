import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/shared/curriculum_model.dart';

class _S {
  final String name;
  final String category;
  final bool compulsory;

  const _S(this.name, this.category, [this.compulsory = false]);
}

final _lower = [
  _S('English Studies', 'Languages', true),
  _S('Mathematics', 'Math & Science', true),
  _S('Basic Science', 'Math & Science', true),
  _S('Nigerian Language', 'Languages', true),
  _S('Nigerian History', 'Society & Values', true),
  _S('Social & Citizenship Studies', 'Society & Values', true),
  _S('Religious Studies (CRS/IS)', 'Religious', true),
  _S('Physical & Health Education', 'Health & Arts', true),
  _S('Cultural & Creative Arts', 'Health & Arts', true),
  _S('Arabic Language', 'Optional'),
];

final _upper = [
  _S('English Studies', 'Languages', true),
  _S('Nigerian Language', 'Languages', true),
  _S('Mathematics', 'Math & Science', true),
  _S('Basic Science & Technology', 'Math & Science', true),
  _S('Basic Digital Literacy', 'Digital', true),
  _S('Pre-Vocational Studies', 'Vocational', true),
  _S('Nigerian History', 'Society & Values', true),
  _S('Social & Citizenship Studies', 'Society & Values', true),
  _S('Religious Studies (CRS/IS)', 'Religious', true),
  _S('Physical & Health Education', 'Health & Arts', true),
  _S('Cultural & Creative Arts', 'Health & Arts', true),
  _S('French', 'Optional'),
  _S('Arabic Language', 'Optional'),
];

const _tradeNames = [
  'Solar Photovoltaic Installation & Maintenance',
  'Fashion Design & Garment Making',
  'Livestock Farming',
  'Beauty & Cosmetology',
  'Computer Hardware & GSM Repairs',
  'Horticulture & Crop Production',
];

final _trades = [for (final n in _tradeNames) _S(n, 'Trade')];

final _jss = [
  _S('English Studies', 'Languages', true),
  _S('Mathematics', 'Math & Science', true),
  _S('Intermediate Science', 'Math & Science', true),
  _S('Digital Technologies', 'Digital', true),
  _S('Nigerian Language', 'Languages', true),
  _S('Nigerian History', 'Society & Values', true),
  _S('Social & Citizenship Studies', 'Society & Values', true),
  _S('Physical & Health Education', 'Health & Arts', true),
  _S('Cultural & Creative Arts', 'Health & Arts', true),
  _S('Religious Studies (CRS/IS)', 'Religious', true),
  _S('Business Studies', 'Elective'),
  _S('French', 'Elective'),
  _S('Arabic Language', 'Elective'),
  ..._trades,
];

const _ssElectives = [
  'Biology', 'Chemistry', 'Physics', 'Further Mathematics', 'Agricultural Science',
  'Geography', 'Technical Drawing', 'Foods & Nutrition', 'Physical Education',
  'Health Education', 'Literature-in-English', 'Government', 'Nigerian History',
  'Christian Religious Studies (CRS)', 'Islamic Studies (IS)', 'Nigerian Language',
  'French', 'Arabic Language', 'Visual Arts', 'Music', 'Home Management',
  'Catering Craft Practice', 'Economics', 'Financial Accounting', 'Commerce', 'Marketing',
];

final _ss = [
  _S('English Language', 'Languages', true),
  _S('General Mathematics', 'Math & Science', true),
  _S('Digital Technologies', 'Digital', true),
  _S('Citizenship and Heritage Studies', 'Society & Values', true),
  ..._trades,
  for (final n in _ssElectives) _S(n, 'Elective'),
];

class CurriculumSeed {
  static List<_S> _forGrade(int n) =>
      n <= 3 ? _lower : n <= 6 ? _upper : n <= 9 ? _jss : _ss;

  // Adds the catalogue and sets every grade's subjects. Teachers already
  // assigned are kept. Renames made in the catalogue are reset to defaults.
  // Returns the number of curriculum rows written.
  static Future<int> loadDefaults() async {
    final db = FirebaseFirestore.instance;
    final ops = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[];

    final catalogue = <String, _S>{};
    for (var n = 1; n <= 12; n++) {
      for (final s in _forGrade(n)) {
        catalogue[slugOf(s.name)] = s;
      }
    }
    catalogue.forEach((id, s) {
      ops.add((
      db.collection('subjects').doc(id),
      {'name': s.name, 'category': s.category},
      ));
    });

    var rows = 0;
    for (var n = 1; n <= 12; n++) {
      final grade = 'Grade $n';
      for (final s in _forGrade(n)) {
        final subjectId = slugOf(s.name);
        ops.add((
        db.collection('curriculum').doc(curriculumDocId(grade, subjectId)),
        {
          'grade': grade,
          'gradeNo': n,
          'subjectId': subjectId,
          'subject': s.name,
          'category': s.category,
          'compulsory': s.compulsory,
        },
        ));
        rows++;
      }
    }

    for (var i = 0; i < ops.length; i += 400) {
      final batch = db.batch();
      for (final op in ops.skip(i).take(400)) {
        batch.set(op.$1, op.$2, SetOptions(merge: true));
      }
      await batch.commit();
    }
    return rows;
  }
}