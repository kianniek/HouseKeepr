import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/core/grocery_parser.dart';
import 'package:housekeepr/core/quantity_unit_formatter.dart';
import 'package:housekeepr/models/grocery_category.dart';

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

  test(
    'GroceryParser handles leading x, digit-starting names, and mid-line fractions',
    () {
      final xylitol = GroceryParser.parseLine('2 xylitol');
      expect(xylitol.quantity, 2.0);
      expect(xylitol.name, 'Xylitol');

      final xylitolWithX = GroceryParser.parseLine('2x xylitol');
      expect(xylitolWithX.quantity, 2.0);
      expect(xylitolWithX.name, 'Xylitol');

      final sevenUpTwo = GroceryParser.parseLine('7UP 2');
      expect(sevenUpTwo.quantity, 2.0);
      expect(sevenUpTwo.name, '7UP');

      final sevenUp = GroceryParser.parseLine('7UP');
      expect(sevenUp.quantity, 1.0);
      expect(sevenUp.hasExplicitQuantity, isFalse);
      expect(sevenUp.name, '7UP');

      final midLineSlash = GroceryParser.parseLine('melk 1/2 L');
      expect(midLineSlash.quantity, 0.5);
      expect(midLineSlash.unit, 'l');
      expect(midLineSlash.name, 'Melk');

      final midLineMixed = GroceryParser.parseLine('tomaten 1 1/2 kg');
      expect(midLineMixed.quantity, 1.5);
      expect(midLineMixed.unit, 'kg');
      expect(midLineMixed.name, 'Tomaten');

      final zeroDenom = GroceryParser.parseLine('1/0 kg zout');
      expect(zeroDenom.quantity, isNot(0.0));
    },
  );

  test('GroceryParser guesses categories with word boundaries', () {
    expect(
      GroceryParser.parseLine('beschuit').category,
      isNot(GroceryCategory.vegetables),
    );
    expect(
      GroceryParser.parseLine('suiker').category,
      isNot(GroceryCategory.vegetables),
    );
    expect(
      GroceryParser.parseLine('kruiden').category,
      isNot(GroceryCategory.vegetables),
    );
    expect(
      GroceryParser.parseLine('salami').category,
      isNot(GroceryCategory.vegetables),
    );
    expect(
      GroceryParser.parseLine('hagelslag').category,
      isNot(GroceryCategory.vegetables),
    );
    expect(
      GroceryParser.parseLine('boterhamworst').category,
      GroceryCategory.meat,
    );
    expect(
      GroceryParser.parseLine('kokosmelk').category,
      isNot(GroceryCategory.dairy),
    );
    expect(
      GroceryParser.parseLine('appelsap').category,
      isNot(GroceryCategory.fruit),
    );
    expect(
      GroceryParser.parseLine('appelstroop').category,
      isNot(GroceryCategory.fruit),
    );

    expect(GroceryParser.parseLine('ui').category, GroceryCategory.vegetables);
    expect(GroceryParser.parseLine('sla').category, GroceryCategory.vegetables);
    expect(GroceryParser.parseLine('boter').category, GroceryCategory.dairy);
    expect(GroceryParser.parseLine('melk').category, GroceryCategory.dairy);
    expect(GroceryParser.parseLine('appel').category, GroceryCategory.fruit);
  });

  test(
    'formatQuantityUnit uses singular for fractional quantities below 2',
    () {
      expect(formatQuantityUnit('stuk', 0.5), 'stuk');
      expect(formatQuantityUnit('stuk', 1), 'stuk');
      expect(formatQuantityUnit('stuk', 1.5), 'stuk');
      expect(formatQuantityUnit('fles', 0.5), 'fles');
      expect(formatQuantityUnit('fles', 1.5), 'fles');
      expect(formatQuantityUnit('pak', 1.5), 'pak');

      expect(formatQuantityUnit('stuk', 0), 'stuks');
      expect(formatQuantityUnit('stuk', 2), 'stuks');
      expect(formatQuantityUnit('stuk', 2.5), 'stuks');
      expect(formatQuantityUnit('fles', 2), 'flessen');
    },
  );
}
