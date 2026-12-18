import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/core/settings_repository.dart';
import 'package:housekeepr/core/sync_mode.dart';
import 'package:housekeepr/cubits/task_cubit.dart';
import 'package:housekeepr/models/task.dart';
import 'package:housekeepr/repositories/task_repository.dart';
import 'package:mocktail/mocktail.dart';

class MockTaskRepository extends Mock implements TaskRepository {}

class MockSettingsRepository extends Mock implements SettingsRepository {}

void main() {
  group('TaskCubit', () {
    late MockTaskRepository mockRepo;
    late MockSettingsRepository mockSettings;

    setUpAll(() {
      registerFallbackValue(<Task>[]);
      registerFallbackValue(Task(id: 'fallback', title: 'Fallback'));
    });

    setUp(() {
      mockRepo = MockTaskRepository();
      mockSettings = MockSettingsRepository();

      // Default stubs
      when(() => mockSettings.getSyncMode()).thenReturn(SyncMode.sync);
      when(
        () => mockRepo.loadTasksPage(
          offset: any(named: 'offset'),
          limit: any(named: 'limit'),
        ),
      ).thenReturn([]);
      when(() => mockRepo.loadTasks()).thenReturn([]);
      when(
        () => mockRepo.materializeOccurrences(
          from: any(named: 'from'),
          to: any(named: 'to'),
        ),
      ).thenAnswer((_) async {});
      when(() => mockRepo.saveTasks(any())).thenAnswer((_) async {});
      when(() => mockRepo.upsertTask(any())).thenAnswer((_) async {});
      when(() => mockRepo.upsertTasks(any())).thenAnswer((_) async {});
      when(() => mockRepo.deleteTask(any())).thenAnswer((_) async {});
      when(() => mockRepo.deleteTasks(any())).thenAnswer((_) async {});
    });

    test('initial state is correct', () async {
      final cubit = TaskCubit(mockRepo, settings: mockSettings);
      expect(cubit.state, TaskState.initial());
      await cubit.close();
    });

    test('emits loaded tasks on initialization', () async {
      final cubit = TaskCubit(mockRepo, settings: mockSettings);
      await cubit.initializationFuture;
      expect(cubit.state.tasks, isEmpty);
      await cubit.close();
    });

    test(
      'adds a task via upsertTask without wiping unpaginated tasks',
      () async {
        final cubit = TaskCubit(mockRepo, settings: mockSettings);
        await cubit.initializationFuture;

        await cubit.addTask(Task(id: '1', title: 'Test Task'));

        expect(cubit.state.tasks.length, 1);
        expect(cubit.state.tasks.first.title, 'Test Task');
        verify(() => mockRepo.upsertTask(any())).called(1);
        verifyNever(() => mockRepo.saveTasks(any()));
        await cubit.close();
      },
    );

    test('addTasksBatch upserts all tasks in a single batch', () async {
      final cubit = TaskCubit(mockRepo, settings: mockSettings);
      await cubit.initializationFuture;

      await cubit.addTasksBatch([
        Task(id: '1', title: 'A'),
        Task(id: '2', title: 'B'),
      ]);

      expect(cubit.state.tasks.length, 2);
      verify(() => mockRepo.upsertTasks(any())).called(1);
      verifyNever(() => mockRepo.saveTasks(any()));
      await cubit.close();
    });

    test('TaskState.props includes hasMore', () {
      const a = TaskState(tasks: [], hasMore: false);
      const b = TaskState(tasks: [], hasMore: true);
      expect(a, isNot(equals(b)));
    });
  });
}
