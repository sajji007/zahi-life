import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/tools/tools_logic.dart';

void main() {
  test('expression evaluator respects precedence, brackets and percent', () {
    expect(evaluateExpression('2+3×4'), 14);
    expect(evaluateExpression('(2+3)*4'), 20);
    expect(evaluateExpression('10÷4'), 2.5);
    expect(evaluateExpression('-3+5'), 2);
    expect(evaluateExpression('50%*200'), 100);
    expect(evaluateExpression('1,000+1'), 1001);
    expect(evaluateExpression('5/0'), isNull);
    expect(evaluateExpression('2+'), isNull);
    expect(evaluateExpression('(2+3'), isNull);
    expect(evaluateExpression('abc'), isNull);
    expect(evaluateExpression(''), isNull);
  });

  test('loan instalment', () {
    expect(Calc.emi(120000, 0, 12), 10000);
    // 100,000 at 12% for 12 months -> 8884.88
    expect(Calc.emi(100000, 12, 12), closeTo(8884.88, 0.01));
    expect(() => Calc.emi(0, 10, 12), throwsArgumentError);
  });

  test('discount, percent change and bill split', () {
    final d = Calc.discount(2000, 15);
    expect(d.saved, 300);
    expect(d.finalPrice, 1700);
    expect(Calc.percentChange(200, 250), 25);
    expect(Calc.percentChange(0, 5), isNull);
    final s = Calc.splitBill(3000, 4, tipPct: 10);
    expect(s.total, 3300);
    expect(s.perPerson, 825);
    expect(() => Calc.splitBill(100, 0), throwsArgumentError);
  });

  test('BMI and its label', () {
    expect(Calc.bmi(70, 175), closeTo(22.86, 0.01));
    expect(Calc.bmiCategory(17), 'Below the usual range');
    expect(Calc.bmiCategory(22), 'Within the usual range');
    expect(Calc.bmiCategory(27), 'Above the usual range');
    expect(Calc.bmiCategory(35), 'Well above the usual range');
  });

  test('age across month and leap-year boundaries', () {
    final a = Calc.age(DateTime(1990, 5, 20), DateTime(2026, 12, 15));
    expect((a.years, a.months, a.days), (36, 6, 25));
    final b = Calc.age(DateTime(2000, 2, 29), DateTime(2026, 2, 28));
    expect(b.years, 25);
    expect(Calc.daysBetween(DateTime(2026, 12, 1), DateTime(2026, 12, 31)), 30);
    expect(() => Calc.age(DateTime(2030), DateTime(2026)), throwsArgumentError);
  });

  test('zakat only above nisab', () {
    expect(Calc.zakat(assets: 100000, nisab: 150000), 0);
    expect(Calc.zakat(assets: 400000, liabilities: 0, nisab: 150000), 10000);
    expect(Calc.zakat(assets: 400000, liabilities: 300000, nisab: 150000), 0);
  });

  test('unit conversions', () {
    expect(Units.convert('length', 'km', 'm', 2), 2000);
    expect(Units.convert('length', 'ft', 'in', 1), closeTo(12, 1e-9));
    expect(Units.convert('weight', 'kg', 'lb', 1), closeTo(2.20462, 1e-5));
    expect(Units.convert('temperature', 'c', 'f', 100), 212);
    expect(Units.convert('temperature', 'f', 'k', 32), closeTo(273.15, 1e-9));
    expect(Units.convert('area', 'kanal', 'marla', 1), closeTo(20, 0.001));
    expect(Units.convert('speed', 'kmh', 'ms', 36), closeTo(10, 1e-9));
  });
}
