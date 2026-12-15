import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/finance/bank_sms.dart';

void main() {
  test('debit card purchase', () {
    final s = parseBankSms('Rs.1,250.00 spent on your HBL Debit Card ending 4321 at SHELL PUMP GULBERG on 15-Dec-26. Avl Bal Rs.20,000')!;
    expect(s.kind, 'expense');
    expect(s.amountMinor, 125000);
    expect(s.merchant, 'SHELL PUMP GULBERG');
    expect(s.category, 'fuel');
    expect(s.date, DateTime(2026, 12, 15));
  });

  test('account debit with PKR', () {
    final s = parseBankSms('Dear Customer, PKR 6,250.00 has been debited from your A/C **1234 at IMTIAZ SUPER MARKET on 14/12/2026.')!;
    expect(s.kind, 'expense');
    expect(s.amountMinor, 625000);
    expect(s.category, 'groceries');
    expect(s.date, DateTime(2026, 12, 14));
    expect(s.merchant, isNot(contains('1234')));
  });

  test('wallet transfer sent', () {
    final s = parseBankSms('You have sent Rs. 500.00 to Ali Raza 03001234567 successfully. TID 1234567890.')!;
    expect(s.kind, 'expense');
    expect(s.amountMinor, 50000);
    expect(s.merchant, 'Ali Raza');
  });

  test('money received', () {
    final s = parseBankSms('PKR 25,000.00 credited to your account 0123 via IBFT from AHMED TRADERS on 01-Dec-2026')!;
    expect(s.kind, 'income');
    expect(s.amountMinor, 2500000);
    expect(s.merchant, 'AHMED TRADERS');
    expect(s.category, isNull);
  });

  test('bill payment', () {
    final s = parseBankSms('Your bill payment of Rs 3,400 to K-Electric is successful.')!;
    expect(s.kind, 'expense');
    expect(s.category, 'bills');
  });

  test('OTP, promotions and balance texts are ignored', () {
    expect(parseBankSms('Your OTP is 482913. Do not share it with anyone.'), isNull);
    expect(parseBankSms('Get 20% off up to Rs 500 at Daraz this weekend!'), isNull);
    expect(parseBankSms('hello'), isNull);
  });

  test('same text gives the same fingerprint', () {
    const t = 'Rs 100 spent at CAFE on 01/12/2026';
    expect(parseBankSms(t)!.ref, parseBankSms('  $t ')!.ref);
  });

  test('several pasted messages are split on blank lines', () {
    expect(splitMessages('one\n\n two \n\n\nthree').length, 3);
  });
}
