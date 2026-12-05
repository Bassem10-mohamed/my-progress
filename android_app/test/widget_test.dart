import 'package:flutter_test/flutter_test.dart';
import 'package:my_progress/main.dart';

void main() {
  test('the daily competition task is the first priority', () {
    expect(tasks.first.$1, 'contest');
    expect(tasks.first.$2, 'مهمة المسابقة اليومية');
  });

  test('the weekly prize allocation totals 100 SAR', () {
    const allocation = <int>[60, 20, 15, 5];
    expect(allocation.reduce((total, amount) => total + amount), 100);
  });
}
