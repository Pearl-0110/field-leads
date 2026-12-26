import 'package:field_leads/lead.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stage names match the server', () {
    expect(Stage.values.map((s) => s.wire),
        ['new', 'contacted', 'interested', 'qualified', 'converted', 'lost']);
  });
}
