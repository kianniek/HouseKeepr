import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/services/recipe_import_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('RecipeImportService', () {
    test('isRecipeUrl validates http/https URLs accurately', () {
      expect(
        RecipeImportService.isRecipeUrl(
          'https://www.ah.nl/allerhande/recept/R-R1193374/lasagne-met-bechamelsaus',
        ),
        isTrue,
      );
      expect(
        RecipeImportService.isRecipeUrl(
          'https://www.jumbo.com/recepten/hutspot-met-rookworst-999615',
        ),
        isTrue,
      );
      expect(RecipeImportService.isRecipeUrl('2 pakken melk'), isFalse);
      expect(
        RecipeImportService.isRecipeUrl(
          'this-is-supposed-to-be-not-a-valid-url',
        ),
        isFalse,
      );
    });

    test('deriveSourceName maps Dutch supermarkets and chef blogs', () {
      expect(
        RecipeImportService.deriveSourceName(
          'https://www.ah.nl/allerhande/recept/R-R1193374/lasagne-met-bechamelsaus',
        ),
        'Albert Heijn',
      );
      expect(
        RecipeImportService.deriveSourceName(
          'https://www.jumbo.com/recepten/hutspot-met-rookworst-999615',
        ),
        'Jumbo',
      );
      expect(
        RecipeImportService.deriveSourceName(
          'https://rutgerbakt.nl/taart-recepten/appeltaart/recept-de-lekkerste-appeltaart/',
        ),
        'rutgerbakt.nl',
      );
    });

    test('parses Albert Heijn style JSON-LD Recipe', () async {
      const html = '''
      <html>
        <head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@type": "Recipe",
            "name": "Romige Pasta Pesto",
            "recipeYield": "4 personen",
            "image": "https://static.ah.nl/pasta.jpg",
            "recipeIngredient": [
              "300 g penne",
              "2 el groene pesto",
              "250 g cherrytomaten"
            ]
          }
          </script>
        </head>
        <body></body>
      </html>
      ''';

      final service = RecipeImportService(
        client: MockClient((_) async => http.Response(html, 200)),
      );

      final recipe = await service.fetchAndParse(
        'https://www.ah.nl/allerhande/recept/R-R1193374/lasagne-met-bechamelsaus',
      );

      expect(recipe.title, 'Romige Pasta Pesto');
      expect(recipe.sourceName, 'Albert Heijn');
      expect(recipe.servings, 4);
      expect(recipe.imageUrl, 'https://static.ah.nl/pasta.jpg');
      expect(recipe.ingredients.length, 3);
      expect(recipe.ingredients[0].name, 'Penne');
      expect(recipe.ingredients[0].quantity, 300);
      expect(recipe.ingredients[0].unit, 'g');
    });

    test(
      'parses @graph JSON-LD Recipe (Jumbo / WordPress Yoast style)',
      () async {
        const html = '''
      <html>
        <head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@graph": [
              { "@type": "WebPage", "name": "Blog" },
              {
                "@type": "Recipe",
                "name": "Klassieke Appeltaart",
                "recipeYield": ["8 stukken"],
                "recipeIngredient": [
                  "400 g zelfrijzend bakmeel",
                  "200 g roomboter"
                ]
              }
            ]
          }
          </script>
        </head>
        <body></body>
      </html>
      ''';

        final service = RecipeImportService(
          client: MockClient((_) async => http.Response(html, 200)),
        );

        final recipe = await service.fetchAndParse(
          'https://www.jumbo.com/recepten/hutspot-met-rookworst-999615',
        );

        expect(recipe.title, 'Klassieke Appeltaart');
        expect(recipe.sourceName, 'Jumbo');
        expect(recipe.servings, 8);
        expect(recipe.ingredients.length, 2);
        expect(recipe.ingredients[1].name, 'Roomboter');
      },
    );

    test('falls back to Microdata when JSON-LD is missing', () async {
      const html = '''
      <html>
        <head><title>Bananenbrood</title></head>
        <body>
          <div itemscope itemtype="http://schema.org/Recipe">
            <h1 itemprop="name">Snel Bananenbrood</h1>
            <ul>
              <li itemprop="recipeIngredient">3 rijpe bananen</li>
              <li itemprop="recipeIngredient">150 g havermout</li>
            </ul>
          </div>
        </body>
      </html>
      ''';

      final service = RecipeImportService(
        client: MockClient((_) async => http.Response(html, 200)),
      );

      final recipe = await service.fetchAndParse(
        'https://rutgerbakt.nl/taart-recepten/appeltaart/recept-de-lekkerste-appeltaart/',
      );

      expect(recipe.title, 'Snel Bananenbrood');
      expect(recipe.sourceName, 'rutgerbakt.nl');
      expect(recipe.ingredients.length, 2);
    });

    test('throws RecipeParseException when no ingredients are found', () async {
      const html = '<html><body><h1>Empty Page</h1></body></html>';
      final service = RecipeImportService(
        client: MockClient((_) async => http.Response(html, 200)),
      );

      expect(
        () => service.fetchAndParse(
          'https://this-is-supposed-to-be-not-a-valid-url.example/no-recipe',
        ),
        throwsA(isA<RecipeParseException>()),
      );
    });

    test('throws RecipeFetchException on HTTP 403/404', () async {
      final service = RecipeImportService(
        client: MockClient((_) async => http.Response('Forbidden', 403)),
      );

      expect(
        () => service.fetchAndParse(
          'https://this-is-supposed-to-be-not-a-valid-url.example/blocked',
        ),
        throwsA(isA<RecipeFetchException>()),
      );
    });

    test('isRecipeUrl blocks loopback and private IP hosts', () {
      expect(RecipeImportService.isRecipeUrl('http://127.0.0.1/a'), isFalse);
      expect(RecipeImportService.isRecipeUrl('http://192.168.1.10/a'), isFalse);
      expect(RecipeImportService.isRecipeUrl('http://10.0.0.1/a'), isFalse);
      expect(
        RecipeImportService.isRecipeUrl('http://localhost.local/a'),
        isFalse,
      );
    });

    test('parseHtml safely handles out-of-range numeric HTML entities', () {
      const html = '''
      <html>
        <head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@type": "Recipe",
            "name": "Test &#99999999; &#x110000; Dish",
            "recipeIngredient": ["100 g pasta"]
          }
          </script>
        </head>
        <body></body>
      </html>
      ''';
      final service = RecipeImportService(
        client: MockClient((_) async => http.Response('', 200)),
      );
      final recipe = service.parseHtml(html, url: 'https://example.com/r');
      expect(recipe.title, contains('&#99999999;'));
      expect(recipe.title, contains('&#x110000;'));
    });

    test(
      'isDisallowedIpBytes blocks IPv4-mapped IPv6, NAT64, 6to4, Teredo',
      () {
        // IPv4-mapped IPv6 (::ffff:0:0/96)
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('::ffff:127.0.0.1'),
          ),
          isTrue,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('::ffff:7f00:1'),
          ),
          isTrue,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('::ffff:169.254.169.254'),
          ),
          isTrue,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('::ffff:8.8.8.8'),
          ),
          isTrue,
        );

        // NAT64 (64:ff9b::/96 and 64:ff9b:1::/48)
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('64:ff9b::127.0.0.1'),
          ),
          isTrue,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('64:ff9b::7f00:1'),
          ),
          isTrue,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('64:ff9b:1::1'),
          ),
          isTrue,
        );

        // 6to4 (2002::/16)
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('2002:7f00:0001::'),
          ),
          isTrue,
        );

        // Teredo (2001::/32)
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('2001:0000:4136:e378:8000:63bf:3fff:fdd2'),
          ),
          isTrue,
        );

        // Public IPv4 and IPv6 remain allowed
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv4Address('8.8.8.8'),
          ),
          isFalse,
        );
        expect(
          RecipeImportService.isDisallowedIpBytes(
            Uri.parseIPv6Address('2606:2800:220:1:248:1893:25c8:1946'),
          ),
          isFalse,
        );
      },
    );

    test(
      'isBlockedHost blocks 0.0.0.0, mapped IPv6, and non-canonical IPv4',
      () {
        expect(RecipeImportService.isBlockedHost('0.0.0.0'), isTrue);
        expect(RecipeImportService.isBlockedHost('[::1]'), isTrue);
        expect(RecipeImportService.isBlockedHost('[::ffff:127.0.0.1]'), isTrue);
        expect(RecipeImportService.isBlockedHost('[64:ff9b::7f00:1]'), isTrue);
        expect(RecipeImportService.isBlockedHost('[2002:7f00:1::]'), isTrue);
        expect(RecipeImportService.isBlockedHost('2130706433'), isTrue);
        expect(RecipeImportService.isBlockedHost('0x7f000001'), isTrue);
        expect(RecipeImportService.isBlockedHost('0177.0.0.1'), isTrue);
        expect(RecipeImportService.isBlockedHost('127.1'), isTrue);
        expect(RecipeImportService.isBlockedHost('localhost.'), isTrue);
        expect(RecipeImportService.isBlockedHost('www.ah.nl'), isFalse);
      },
    );

    test('fetchAndParse blocks HTTPS to HTTP redirect downgrade', () async {
      final service = RecipeImportService(
        client: MockClient((req) async {
          return http.Response(
            '',
            302,
            headers: {'location': 'http://www.ah.nl/recept'},
          );
        }),
      );

      expect(
        () => service.fetchAndParse('https://www.ah.nl/allerhande/recept/1'),
        throwsA(
          isA<RecipeFetchException>().having(
            (e) => e.message,
            'message',
            contains('downgrade'),
          ),
        ),
      );
    });

    test('fetchAndParse handles invalid redirect location safely', () async {
      final service = RecipeImportService(
        client: MockClient((req) async {
          return http.Response('', 302, headers: {'location': 'http://[::1'});
        }),
      );

      expect(
        () => service.fetchAndParse('https://www.ah.nl/allerhande/recept/1'),
        throwsA(
          isA<RecipeFetchException>().having(
            (e) => e.message,
            'message',
            contains('Invalid redirect URL'),
          ),
        ),
      );
    });

    test(
      'fetchAndParse invokes custom hostValidator for SSRF checks',
      () async {
        final service = RecipeImportService(
          client: MockClient((_) async => http.Response('<html></html>', 200)),
          hostValidator: (_) async {
            throw const FormatException(
              'Blocked recipe URL resolving to private/local address.',
            );
          },
        );

        expect(
          () => service.fetchAndParse('https://evil.example/recipe'),
          throwsA(
            isA<RecipeFetchException>().having(
              (e) => e.message,
              'message',
              contains('private/local'),
            ),
          ),
        );
      },
    );
  });
}
