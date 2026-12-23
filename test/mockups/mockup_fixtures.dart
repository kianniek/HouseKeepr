import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:housekeepr/core/settings_repository.dart';
import 'package:housekeepr/core/sync_mode.dart';
import 'package:housekeepr/models/grocery_category.dart';
import 'package:housekeepr/models/grocery_item.dart';
import 'package:housekeepr/models/medication.dart';
import 'package:housekeepr/models/task.dart';
import 'package:housekeepr/repositories/grocery_repository.dart';
import 'package:housekeepr/repositories/local_medication_repository.dart';
import 'package:housekeepr/repositories/task_repository.dart';
import 'package:housekeepr/services/profile_apis.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Neutral fixture data and lightweight fakes used by the headless mockup
/// screenshot generator. Zero Firebase or live network calls are made.
class MockupFixtures {
  MockupFixtures._();

  static const String userId = 'mockup-user-1';
  static const String partnerId = 'mockup-user-2';
  static const String householdId = 'mockup-household-1';
  static const String userName = 'Alex Morgan';
  static const String partnerName = 'Sam Rivera';
  static const String userEmail = 'alex.morgan@example.com';

  /// Reference date anchored to today so relative labels ("Today", "Tomorrow",
  /// "Due Soon") render naturally.
  static DateTime get now {
    final today = DateTime.now();
    return DateTime(today.year, today.month, today.day, 10, 30);
  }

  /// Neutral SharedPreferences values for Dashboard, Weather, Medications,
  /// Budget, and Tools Library.
  static Map<String, Object> sharedPrefsValues() {
    final location = {
      'name': 'Amsterdam',
      'country': 'Netherlands',
      'latitude': 52.3676,
      'longitude': 4.9041,
    };

    return {
      // WeatherCard preferences
      'weather_card_location_v1': jsonEncode(location),
      'weather_card_target_times_v1': <String>['08:00', '13:00', '19:00'],
      'weather_card_show_multiple_v1': true,
      // Tools library default list view
      'tools_library_is_grid_view': false,
      // Personal budget neutral sample values
      'pb_salary': 3400.0,
      'pb_fixedCosts': 420.0,
      'pb_householdExpenses': 1850.0,
      'pb_householdMembers': 2,
      'pb_rent': 1450.0,
      'pb_services': 120.0,
      'pb_insurance': 85.0,
      'pb_internet': 55.0,
      'pb_electricity': 105.0,
      'pb_water': 35.0,
      // Shopping list expanded completed section
      'shopping_completed_expanded_v1': true,
    };
  }

  static List<Task> tasks() {
    final base = now;
    return [
      Task(
        id: 't1',
        title: 'Vacuum living room rug',
        description: 'Quick pass under the sofa and coffee table.',
        room: 'Living Room',
        priority: TaskPriority.high,
        assignedToId: userId,
        assignedToName: userName,
        deadline: base,
      ),
      Task(
        id: 't2',
        title: 'Unload dishwasher',
        room: 'Kitchen',
        priority: TaskPriority.medium,
        assignedToId: partnerId,
        assignedToName: partnerName,
        deadline: base.add(const Duration(hours: 3)),
      ),
      Task(
        id: 't3',
        title: 'Water balcony plants',
        description: 'Check soil moisture before watering herbs.',
        room: 'Balcony',
        priority: TaskPriority.low,
        assignedToId: userId,
        assignedToName: userName,
        deadline: base.add(const Duration(days: 1)),
      ),
      Task(
        id: 't4',
        title: 'Wipe kitchen counters',
        room: 'Kitchen',
        priority: TaskPriority.medium,
        assignedToId: userId,
        assignedToName: userName,
        deadline: base.subtract(const Duration(days: 1)),
        completed: true,
      ),
      Task(
        id: 't5',
        title: 'Clean bathroom mirror & sink',
        room: 'Bathroom',
        priority: TaskPriority.medium,
        assignedToId: partnerId,
        assignedToName: partnerName,
        deadline: base.add(const Duration(days: 4)),
      ),
      Task(
        id: 't6',
        title: 'Change bed sheets',
        room: 'Bedroom',
        priority: TaskPriority.low,
        isHouseholdTask: true,
        deadline: base.add(const Duration(days: 7)),
      ),
      Task(
        id: 't7',
        title: 'Sort pantry shelves',
        room: 'Kitchen',
        priority: TaskPriority.low,
        isHouseholdTask: true,
      ),
      Task(
        id: 't8',
        title: 'Donate old winter coats',
        room: 'Hallway',
        priority: TaskPriority.low,
        assignedToId: userId,
        assignedToName: userName,
      ),
    ];
  }

  static List<GroceryItem> groceryItems() {
    final base = now;
    return [
      GroceryItem(
        id: 'g1',
        name: 'Honeycrisp Apples',
        quantity: 6,
        category: GroceryCategory.fruit,
        createdAt: base.subtract(const Duration(hours: 5)),
      ),
      GroceryItem(
        id: 'g2',
        name: 'Fresh Spinach',
        quantity: 200,
        unit: 'g',
        category: GroceryCategory.vegetables,
        createdAt: base.subtract(const Duration(hours: 4)),
      ),
      GroceryItem(
        id: 'g3',
        name: 'Cherry Tomatoes',
        quantity: 1,
        unit: 'pack',
        category: GroceryCategory.vegetables,
        createdAt: base.subtract(const Duration(hours: 4)),
      ),
      GroceryItem(
        id: 'g4',
        name: 'Oat Milk',
        quantity: 2,
        unit: 'L',
        category: GroceryCategory.dairy,
        createdAt: base.subtract(const Duration(hours: 3)),
      ),
      GroceryItem(
        id: 'g5',
        name: 'Greek Yogurt',
        quantity: 500,
        unit: 'g',
        category: GroceryCategory.dairy,
        createdAt: base.subtract(const Duration(hours: 3)),
      ),
      GroceryItem(
        id: 'g6',
        name: 'Sourdough Bread',
        quantity: 1,
        unit: 'loaf',
        category: GroceryCategory.bakery,
        createdAt: base.subtract(const Duration(hours: 2)),
      ),
      GroceryItem(
        id: 'g7',
        name: 'Whole Bean Coffee',
        quantity: 1,
        unit: 'bag',
        category: GroceryCategory.coffeeAndTea,
        note: 'Medium roast',
        createdAt: base.subtract(const Duration(hours: 2)),
      ),
      GroceryItem(
        id: 'g8',
        name: 'Dish Soap',
        quantity: 1,
        category: GroceryCategory.household,
        createdAt: base.subtract(const Duration(hours: 1)),
      ),
      GroceryItem(
        id: 'g9',
        name: 'Free-Range Eggs',
        quantity: 12,
        category: GroceryCategory.dairy,
        checked: true,
        checkedAt: base.subtract(const Duration(minutes: 30)),
        createdAt: base.subtract(const Duration(days: 1)),
      ),
      GroceryItem(
        id: 'g10',
        name: 'Bananas',
        quantity: 5,
        category: GroceryCategory.fruit,
        checked: true,
        checkedAt: base.subtract(const Duration(minutes: 25)),
        createdAt: base.subtract(const Duration(days: 1)),
      ),
      // Recently deleted items for RecentlyDeletedPage
      GroceryItem(
        id: 'gd1',
        name: 'Sparkling Water',
        quantity: 4,
        unit: 'bottles',
        category: GroceryCategory.beverages,
        isDeleted: true,
        deletedAt: base.subtract(const Duration(hours: 6)),
        createdAt: base.subtract(const Duration(days: 2)),
      ),
      GroceryItem(
        id: 'gd2',
        name: 'Olive Oil',
        quantity: 1,
        unit: 'bottle',
        category: GroceryCategory.sauces,
        isDeleted: true,
        deletedAt: base.subtract(const Duration(days: 1, hours: 3)),
        createdAt: base.subtract(const Duration(days: 4)),
      ),
      GroceryItem(
        id: 'gd3',
        name: 'Dark Chocolate',
        quantity: 2,
        unit: 'bars',
        category: GroceryCategory.snacks,
        isDeleted: true,
        deletedAt: base.subtract(const Duration(days: 2)),
        createdAt: base.subtract(const Duration(days: 5)),
      ),
    ];
  }

  static Future<LocalMedicationRepository> seedMedicationRepository() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = LocalMedicationRepository(prefs: prefs);
    final meds = [
      Medication(
        id: 'm1',
        name: 'Vitamin D3',
        dosage: '1000 IU',
        notificationTimes: [MedicationTime(hour: 8, minute: 0)],
        recurrenceType: MedicationRecurrenceType.daily,
        startDate: now.subtract(const Duration(days: 30)),
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      Medication(
        id: 'm2',
        name: 'Omega-3',
        dosage: '1 softgel',
        notificationTimes: [MedicationTime(hour: 12, minute: 30)],
        recurrenceType: MedicationRecurrenceType.daily,
        startDate: now.subtract(const Duration(days: 20)),
        createdAt: now.subtract(const Duration(days: 20)),
      ),
      Medication(
        id: 'm3',
        name: 'Magnesium',
        dosage: '200 mg',
        notificationTimes: [MedicationTime(hour: 21, minute: 30)],
        recurrenceType: MedicationRecurrenceType.daily,
        startDate: now.subtract(const Duration(days: 14)),
        createdAt: now.subtract(const Duration(days: 14)),
      ),
    ];

    for (final med in meds) {
      await repo.saveMedication(med);
    }

    // Mark morning Vitamin D3 as already taken for realistic progress state.
    final today = DateTime.now();
    final todayDoses = meds.first.generateDosesForDate(today);
    if (todayDoses.isNotEmpty) {
      await repo.recordDoseStatus(
        doseId: todayDoses.first.id,
        medicationId: meds.first.id,
        dateKey: Medication.dateToKey(today),
        status: DoseStatus.taken,
      );
    }
    return repo;
  }

  /// Open-Meteo compatible neutral forecast JSON (partly cloudy Amsterdam spring).
  static Map<String, dynamic> openMeteoForecastJson() {
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final hourlyTimes = <String>[];
    final hourlyTemps = <double>[];
    final hourlyCodes = <int>[];

    for (var i = 0; i < 48; i++) {
      final dt = startOfDay.add(Duration(hours: i));
      hourlyTimes.add(dt.toIso8601String().substring(0, 16));
      final hour = dt.hour;
      final temp = hour < 7
          ? 11.0 + (hour * 0.3)
          : hour < 15
          ? 13.0 + ((hour - 7) * 0.8)
          : 19.0 - ((hour - 15) * 0.6);
      hourlyTemps.add(double.parse(temp.toStringAsFixed(1)));
      hourlyCodes.add(hour >= 10 && hour <= 17 ? 1 : 2);
    }

    final dailyTimes = <String>[];
    final dailyMax = <double>[19.0, 17.0, 21.0, 16.0, 18.0];
    final dailyMin = <double>[11.0, 10.0, 12.0, 9.0, 11.0];
    final dailyCodes = <int>[1, 61, 0, 3, 2];
    for (var i = 0; i < 5; i++) {
      final dt = startOfDay.add(Duration(days: i));
      dailyTimes.add(dt.toIso8601String().substring(0, 10));
    }

    return {
      'current': {
        'temperature_2m': 16.5,
        'apparent_temperature': 15.8,
        'relative_humidity_2m': 62,
        'wind_speed_10m': 14.2,
        'weather_code': 1,
      },
      'hourly': {
        'time': hourlyTimes,
        'temperature_2m': hourlyTemps,
        'weather_code': hourlyCodes,
      },
      'daily': {
        'time': dailyTimes,
        'temperature_2m_max': dailyMax,
        'temperature_2m_min': dailyMin,
        'weather_code': dailyCodes,
      },
    };
  }

  static fb.User createMockUser() {
    final user = _MockFbUser();
    when(() => user.uid).thenReturn(userId);
    when(() => user.displayName).thenReturn(userName);
    when(() => user.email).thenReturn(userEmail);
    when(() => user.photoURL).thenReturn(null);
    return user;
  }
}

class _MockFbUser extends Mock implements fb.User {}

class MockTaskRepo extends Mock implements TaskRepository {}

class MockSettingsRepo extends Mock implements SettingsRepository {}

MockTaskRepo createMockTaskRepository(List<Task> initialTasks) {
  final repo = MockTaskRepo();
  final store = List<Task>.from(initialTasks);
  when(
    () => repo.loadTasksPage(
      offset: any(named: 'offset'),
      limit: any(named: 'limit'),
    ),
  ).thenReturn(store);
  when(() => repo.loadTasks()).thenReturn(store);
  when(
    () => repo.materializeOccurrences(
      from: any(named: 'from'),
      to: any(named: 'to'),
    ),
  ).thenAnswer((_) async {});
  when(() => repo.saveTasks(any())).thenAnswer((_) async {});
  return repo;
}

MockSettingsRepo createMockSettingsRepository() {
  final repo = MockSettingsRepo();
  when(() => repo.getSyncMode()).thenReturn(SyncMode.localOnly);
  return repo;
}

class FakeGroceryRepository extends GroceryRepository {
  List<GroceryItem> _items;

  FakeGroceryRepository([List<GroceryItem>? initial])
    : _items = List<GroceryItem>.from(initial ?? const []);

  @override
  List<GroceryItem> loadItems() => List<GroceryItem>.from(_items);

  @override
  Future<void> saveItem(GroceryItem item) async {
    final idx = _items.indexWhere((i) => i.id == item.id);
    if (idx >= 0) {
      _items[idx] = item;
    } else {
      _items.add(item);
    }
  }

  @override
  Future<void> saveItems(List<GroceryItem> items) async {
    _items = List<GroceryItem>.from(items);
  }

  @override
  Future<void> deleteItem(String id) async {
    _items.removeWhere((i) => i.id == id);
  }

  @override
  Future<void> updateOrder(List<String> order) async {}

  @override
  Future<void> clearAll() async {
    _items.clear();
  }

  @override
  Future<void> overwriteAll(List<GroceryItem> items) async {
    _items = List<GroceryItem>.from(items);
  }
}

/// Fake [ProfileApis] so ProfilePage renders without Firebase.
ProfileApis createFakeProfileApis() {
  return ProfileApis(
    auth: _FakeAuthApi(),
    firestore: _FakeFirestoreApi(),
    storage: _FakeStorageApi(),
    picker: _FakeImagePickerApi(),
    useCropper: false,
    skipImageProcessing: true,
  );
}

class _FakeAuthApi implements AuthApi {
  @override
  fb.User? get currentUser => MockupFixtures.createMockUser();
}

class _FakeFirestoreApi implements FirestoreApi {
  @override
  FirestoreCollection collection(String path) => _FakeFirestoreCollection();
}

class _FakeFirestoreCollection implements FirestoreCollection {
  @override
  FirestoreDocument doc(String id) => _FakeFirestoreDocument();
}

class _FakeFirestoreDocument implements FirestoreDocument {
  @override
  Future<void> set(Map<String, dynamic> data, {bool merge = false}) async {}

  @override
  Future<Map<String, dynamic>?> get() async => {
    'displayName': MockupFixtures.userName,
    'personalColor': 0xFFE65100,
  };

  @override
  Future<void> delete() async {}
}

class _FakeStorageApi implements StorageApi {
  @override
  StorageRef ref(String path) => _FakeStorageRef();
}

class _FakeStorageRef implements StorageRef {
  @override
  Future<void> putData(Uint8List data, [dynamic metadata]) async {}

  @override
  Future<String> getDownloadURL() async => '';
}

class _FakeImagePickerApi implements ImagePickerApi {
  @override
  Future<dynamic> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) async => null;
}

/// Installs an [HttpOverrides] that intercepts Open-Meteo requests and returns
/// deterministic neutral forecast data.
class MockupHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _FakeHttpClient();
  }
}

class _FakeHttpClient extends Fake implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeHttpClientRequest(url);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest(url);

  @override
  void close({bool force = false}) {}
}

class _FakeHttpClientRequest extends Fake implements HttpClientRequest {
  final Uri url;
  final _headers = _FakeHttpHeaders();

  _FakeHttpClientRequest(this.url);

  @override
  Uri get uri => url;

  @override
  String get method => 'GET';

  @override
  HttpHeaders get headers => _headers;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  bool bufferOutput = true;

  @override
  int contentLength = -1;

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<HttpClientResponse> close() async {
    if (url.host.contains('open-meteo.com')) {
      final body = jsonEncode(MockupFixtures.openMeteoForecastJson());
      return _FakeHttpClientResponse(body, HttpStatus.ok);
    }
    if (url.host.contains('googleapis.com') &&
        url.path.contains('/calendar/v3/users/me/calendarList')) {
      final body = jsonEncode({
        'kind': 'calendar#calendarList',
        'items': [
          {
            'kind': 'calendar#calendarListEntry',
            'id': 'primary',
            'summary': 'Household',
            'primary': true,
          },
        ],
      });
      return _FakeHttpClientResponse(body, HttpStatus.ok);
    }
    if (url.host.contains('googleapis.com') &&
        url.path.contains('/calendar/v3/calendars/') &&
        url.path.endsWith('/events')) {
      final tomorrow = MockupFixtures.now.add(const Duration(days: 1));
      final start = DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        19,
        0,
      );
      final end = start.add(const Duration(hours: 2));
      final body = jsonEncode({
        'kind': 'calendar#events',
        'items': [
          {
            'kind': 'calendar#event',
            'id': 'evt-1',
            'summary': 'Dinner with friends',
            'location': 'City Center',
            'start': {'dateTime': start.toUtc().toIso8601String()},
            'end': {'dateTime': end.toUtc().toIso8601String()},
          },
        ],
      });
      return _FakeHttpClientResponse(body, HttpStatus.ok);
    }
    return _FakeHttpClientResponse('{}', HttpStatus.notFound);
  }
}

class _FakeHttpHeaders extends Fake implements HttpHeaders {
  final Map<String, String> _values;

  _FakeHttpHeaders([this._values = const {}]);

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  String? value(String name) => _values[name.toLowerCase()];

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach((key, val) => action(key, [val]));
  }
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final List<int> _bytes;
  @override
  final int statusCode;

  _FakeHttpClientResponse(String body, this.statusCode)
    : _bytes = utf8.encode(body);

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  HttpHeaders get headers => _FakeHttpHeaders({
    HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8',
  });

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Not Found';

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  X509Certificate? get certificate => null;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => const [];

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) async => this;

  @override
  Future<Socket> detachSocket() =>
      Future.error(UnsupportedError('detachSocket not supported'));

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
