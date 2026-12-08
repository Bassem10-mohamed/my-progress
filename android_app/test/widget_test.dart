import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the weekly prize allocation totals 100 SAR', () {
    const allocation = <int>[60, 20, 15, 5];
    expect(allocation.reduce((total, amount) => total + amount), 100);
  });
}
