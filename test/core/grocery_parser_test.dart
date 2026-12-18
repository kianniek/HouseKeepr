import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/core/grocery_parser.dart';

void main() {
  test('GroceryParser parses unicode and slash fractions with units', () {
    final half = GroceryParser.parseLine('1 ½ L melk');
    expect(half.quantity, 1.5);
    expect(half.unit, 'l');
    expect(half.name.toLowerCase(), 'melk');

    final slash = GroceryParser.parseLine('1/2 kg tomaten');
    expect(slash.quantity, 0.5);
    expect(slash.unit, 'kg');
    expect(slash.name.toLowerCase(), 'tomaten');

    final garlic = GroceryParser.parseLine('2 tenen knoflook');
    expect(garlic.quantity, 2.0);
    expect(garlic.unit, 'teen');
    expect(garlic.name, 'Knoflook');
  });
}
