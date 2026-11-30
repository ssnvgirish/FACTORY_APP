import 'package:factory_app/core/utils/report_week_range.dart';
import 'package:factory_app/core/widgets/report_list_page_shell.dart';
import 'package:factory_app/features/auth/domain/entities/user_entity.dart';
import 'package:factory_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:factory_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository extends Fake implements AuthRepository {
  final AppUser? user;
  _FakeAuthRepository(this.user);
  @override
  Future<AppUser?> getCurrentUser() async => user;
}

Future<AuthBloc> _authBlocWith(AppUser? user) async {
  final bloc = AuthBloc(authRepository: _FakeAuthRepository(user));
  final done = bloc.stream.firstWhere(
    (s) => s is AuthAuthenticated || s is AuthUnauthenticated,
  );
  bloc.add(AuthCheckRequested());
  await done;
  return bloc;
}

void main() {
  testWidgets(
    'defaults to the last seven days and hides an empty machine filter',
    (tester) async {
      final queries = <ReportListQuery>[];
      final today = ReportWeekRange.dateOnly(DateTime.now());

      await tester.pumpWidget(
        MaterialApp(
          home: ReportListPageShell(
            title: 'Reports',
            onQueryChanged: queries.add,
            bodyBuilder: (_, query) => const SizedBox(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('From Date'), findsOneWidget);
      expect(find.text('To Date'), findsOneWidget);
      expect(find.text('Machine'), findsNothing);
      expect(queries, hasLength(1));
      expect(queries.single.startDate, today.subtract(const Duration(days: 6)));
      expect(queries.single.endDate, today);
    },
  );

  testWidgets('shows the machine filter when machines are supplied', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportListPageShell(
          title: 'Reports',
          machines: const ['Machine 1'],
          onQueryChanged: (_) {},
          bodyBuilder: (_, query) => const SizedBox(),
        ),
      ),
    );

    expect(find.text('Machine'), findsOneWidget);
    expect(find.text('All machines'), findsOneWidget);
  });

  testWidgets(
    'retains the last valid query until an invalid end date is corrected',
    (tester) async {
      final queries = <ReportListQuery>[];
      ReportListQuery? lastBuiltQuery;
      final today = ReportWeekRange.dateOnly(DateTime.now());
      final invalidEnd = today.subtract(const Duration(days: 7));
      final validEnd = today.subtract(const Duration(days: 5));

      await tester.pumpWidget(
        MaterialApp(
          home: ReportListPageShell(
            title: 'Reports',
            onQueryChanged: queries.add,
            bodyBuilder: (_, query) {
              lastBuiltQuery = query;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();

      await _selectDate(tester, 'To Date', invalidEnd);

      expect(find.text('To Date cannot be before From Date'), findsOneWidget);
      expect(queries, hasLength(1));
      expect(lastBuiltQuery, same(queries.single));

      await _selectDate(tester, 'To Date', validEnd);

      expect(find.text('To Date cannot be before From Date'), findsNothing);
      expect(queries, hasLength(2));
      expect(queries.last.startDate, today.subtract(const Duration(days: 6)));
      expect(queries.last.endDate, validEnd);
      expect(lastBuiltQuery, same(queries.last));
    },
  );

  testWidgets(
    'retains the last valid query until an invalid start date is corrected',
    (tester) async {
      final queries = <ReportListQuery>[];
      ReportListQuery? lastBuiltQuery;
      final today = ReportWeekRange.dateOnly(DateTime.now());
      final validEnd = today.subtract(const Duration(days: 5));
      final invalidStart = today.subtract(const Duration(days: 4));
      final validStart = today.subtract(const Duration(days: 6));

      await tester.pumpWidget(
        MaterialApp(
          home: ReportListPageShell(
            title: 'Reports',
            onQueryChanged: queries.add,
            bodyBuilder: (_, query) {
              lastBuiltQuery = query;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();

      await _selectDate(tester, 'To Date', validEnd);
      expect(queries, hasLength(2));
      expect(queries.last.endDate, validEnd);
      expect(lastBuiltQuery, same(queries.last));

      await _selectDate(tester, 'From Date', invalidStart);

      expect(find.text('To Date cannot be before From Date'), findsOneWidget);
      expect(queries, hasLength(2));
      expect(lastBuiltQuery, same(queries.last));

      await _selectDate(tester, 'From Date', validStart);

      expect(find.text('To Date cannot be before From Date'), findsNothing);
      expect(queries, hasLength(3));
      expect(queries.last.startDate, validStart);
      expect(queries.last.endDate, validEnd);
      expect(lastBuiltQuery, same(queries.last));
    },
  );

  testWidgets('reloads the current filters after a successful save', (
    tester,
  ) async {
    final bloc = _SaveBloc();
    addTearDown(bloc.close);
    final queries = <ReportListQuery>[];

    await tester.pumpWidget(
      MaterialApp(
        home: ReportListPageShell(
          title: 'Reports',
          refreshBloc: bloc,
          refreshWhen: (state) => state == _SaveState.saved,
          onQueryChanged: queries.add,
          bodyBuilder: (_, query) => const SizedBox(),
        ),
      ),
    );
    await tester.pump();
    expect(queries, hasLength(1));

    bloc.add(const _SaveRequested());
    await tester.pump();

    expect(queries, hasLength(2));
    expect(queries.last.startDate, queries.first.startDate);
    expect(queries.last.endDate, queries.first.endDate);
  });

  testWidgets(
    'restricted operator sees only their machine and it auto-selects',
    (tester) async {
      final bloc = await _authBlocWith(
        AppUser(
          uid: 'u1',
          name: 'Op',
          roles: const ['machine_operator'],
          assignedMachines: const ['Machine 1'],
        ),
      );
      addTearDown(bloc.close);
      final queries = <ReportListQuery>[];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: ReportListPageShell(
              title: 'Reports',
              machines: const ['Machine 1', 'Machine 2'],
              onQueryChanged: queries.add,
              bodyBuilder: (_, query) => const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('All machines'), findsNothing);
      expect(find.text('Machine 1'), findsOneWidget);
      expect(find.text('Machine 2'), findsNothing);
      expect(queries.single.machineNumber, 'Machine 1');
    },
  );

  testWidgets(
    'operator with no machine in the section sees an access message',
    (tester) async {
      final bloc = await _authBlocWith(
        AppUser(
          uid: 'u1',
          name: 'Op',
          roles: const ['machine_operator'],
          assignedMachines: const ['Sheet Machine 3'],
        ),
      );
      addTearDown(bloc.close);
      final queries = <ReportListQuery>[];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: ReportListPageShell(
              title: 'Frame Reports',
              machines: const ['Frame Machine 1'],
              onQueryChanged: queries.add,
              bodyBuilder: (_, query) => const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('access to any machines'), findsOneWidget);
      expect(queries, isEmpty);
    },
  );
}

enum _SaveState { idle, saved }

class _SaveRequested {
  const _SaveRequested();
}

class _SaveBloc extends Bloc<_SaveRequested, _SaveState> {
  _SaveBloc() : super(_SaveState.idle) {
    on<_SaveRequested>((event, emit) => emit(_SaveState.saved));
  }
}

Future<void> _selectDate(
  WidgetTester tester,
  String fieldLabel,
  DateTime date,
) async {
  final field = find.ancestor(
    of: find.text(fieldLabel),
    matching: find.byType(InkWell),
  );
  await tester.tap(field);
  await tester.pumpAndSettle();

  final calendar = tester.widget<CalendarDatePicker>(
    find.byType(CalendarDatePicker),
  );
  calendar.onDateChanged(date);
  await tester.pump();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
