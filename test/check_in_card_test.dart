import 'package:aura_quest/core/offline/pending_check_in.dart';
import 'package:aura_quest/core/theme/app_colors.dart';
import 'package:aura_quest/core/theme/app_theme.dart';
import 'package:aura_quest/features/auth/application/auth_providers.dart';
import 'package:aura_quest/features/challenges/application/challenge_providers.dart';
import 'package:aura_quest/features/challenges/data/challenge_repository.dart';
import 'package:aura_quest/features/challenges/domain/challenge.dart';
import 'package:aura_quest/features/challenges/domain/quest_preview.dart';
import 'package:aura_quest/features/challenges/presentation/widgets/challenge_card.dart';
import 'package:aura_quest/features/challenges/presentation/widgets/check_in_card.dart';
import 'package:aura_quest/features/challenges/presentation/widgets/join_by_code_sheet.dart';
import 'package:aura_quest/features/friends/application/friends_providers.dart';
import 'package:aura_quest/features/friends/domain/league.dart';
import 'package:aura_quest/features/friends/presentation/widgets/friend_league_section.dart';
import 'package:aura_quest/features/home/application/home_providers.dart';
import 'package:aura_quest/features/home/domain/momentum.dart';
import 'package:aura_quest/features/home/presentation/widgets/momentum_card.dart';
import 'package:aura_quest/features/profile/domain/badges.dart';
import 'package:aura_quest/features/profile/presentation/widgets/badge_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _now = DateTime.now().toUtc();
final _today = DateTime.utc(_now.year, _now.month, _now.day);

Challenge _quest({
  int startsIn = -3,
  bool checkedIn = false,
  String status = 'active',
  GoalType goal = GoalType.check,
  CheckinPeriod period = CheckinPeriod.daily,
  int inPeriod = 0,
  bool restToday = false,
}) =>
    Challenge(
      id: 'q',
      creatorId: 'u',
      title: 'Meditate',
      description: '',
      durationDays: 30,
      auraGain: 100,
      auraPenalty: 25,
      maxStrikes: 3,
      startsOn: _today.add(Duration(days: startsIn)),
      createdAt: _today,
      checkedInToday: checkedIn,
      checkInsInPeriod: inPeriod,
      checkinPeriod: period,
      checkinsPerPeriod: period == CheckinPeriod.daily ? 1 : 2,
      myStatus: status,
      goalType: goal,
      activeWeekdays: [
        for (var d = 1; d <= 7; d++)
          if (!restToday || d != _today.weekday) d
      ],
    );

class _Pending extends PendingCheckInsNotifier {
  _Pending(super.queue, List<PendingCheckIn> items) {
    state = items;
  }
  @override
  Future<void> load() async {}
}

class _CodeRepo implements ChallengeRepository {
  _CodeRepo({this.refusal, this.error});
  final String? refusal;
  final Object? error;
  String? asked;

  @override
  Future<QuestPreview> previewQuestByCode(String code) async {
    asked = code;
    if (error != null) throw error!;
    return QuestPreview(
        quest: _quest(),
        owner: 'mila',
        members: 1,
        alreadyJoined: false,
        refusal: refusal);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, Widget child,
    {List<PendingCheckIn> pending = const [],
    List<Override> overrides = const [],
    double width = 400,
    double textScale = 1,
    AppThemeType type = AppThemeType.neoBrutalist,
    AppThemeMode mode = AppThemeMode.light}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentUserProvider.overrideWithValue(null),
      myBlackoutProvider.overrideWith((ref, id) => null),
      pendingCheckInsProvider.overrideWith(
          (ref) => _Pending(ref.watch(offlineCheckInQueueProvider), pending)),
      ...overrides,
    ],
    child: MaterialApp(
      theme: AppTheme.build(type, mode),
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 2400), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });
  tearDown(
      () => AppColors.apply(AppThemeType.neoBrutalist, AppThemeMode.light));

  final button = find.byKey(const Key('quest-check-in'));

  group('the check-in on the quest page', () {
    Future<void> show(WidgetTester tester, Challenge quest,
            {List<PendingCheckIn> pending = const []}) =>
        _pump(
            tester,
            QuestCheckInCard(
                challenge: quest,
                doneToday: quest.checkedInToday || pending.isNotEmpty),
            pending: pending);

    testWidgets('offers the check-in when one is due', (tester) async {
      await show(tester, _quest());
      expect(button, findsOneWidget);
      expect(find.textContaining('+100'), findsOneWidget);
    });

    testWidgets('has no button when the server would refuse', (tester) async {
      for (final (quest, title) in [
        (_quest(checkedIn: true), 'Done for today'),
        (_quest(startsIn: 2), 'Not started yet'),
        (_quest(restToday: true), 'Rest day'),
        (_quest(startsIn: -40), 'The last day is over'),
      ]) {
        await show(tester, quest);
        expect(button, findsNothing, reason: title);
        expect(find.text(title), findsOneWidget);
      }
    });

    testWidgets('says so when a check-in waits for the network',
        (tester) async {
      await show(tester, _quest(), pending: [
        PendingCheckIn(
            challengeId: 'q',
            questTitle: 'Meditate',
            timestamp: _now,
            date: _today),
      ]);
      expect(find.text('Saved on this device'), findsOneWidget);
      expect(button, findsNothing);
    });

    testWidgets('promises no reward for a bonus day', (tester) async {
      await show(tester, _quest(period: CheckinPeriod.weekly, inPeriod: 2));
      expect(find.text('Log bonus'), findsOneWidget);
      expect(find.textContaining('+100'), findsNothing);
    });

    test('leaves counting, avoid and settled quests alone', () {
      expect(QuestCheckInCard.appliesTo(_quest()), isTrue);
      for (final quest in [
        _quest(goal: GoalType.progress),
        _quest(goal: GoalType.avoid),
        _quest(status: 'completed'),
        _quest(status: 'eliminated'),
      ]) {
        expect(QuestCheckInCard.appliesTo(quest), isFalse);
      }
    });
  });

  testWidgets('the quest card offers no check-in on days without one',
      (tester) async {
    await _pump(tester, ChallengeCard(challenge: _quest(restToday: true)));
    expect(find.text('Rest day'), findsOneWidget);
    await _pump(tester, ChallengeCard(challenge: _quest(startsIn: 3)));
    expect(find.text('Soon'), findsOneWidget);
    // The Quests tab is an overview: checking in happens on Home and in
    // the quest itself, so no card carries a button for it.
    await _pump(tester, ChallengeCard(challenge: _quest()));
    expect(find.byType(ElevatedButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  group('joining with a code', () {
    Future<_CodeRepo> open(WidgetTester tester, _CodeRepo repo) async {
      await _pump(tester, const JoinByCodeSheet(),
          overrides: [challengeRepositoryProvider.overrideWithValue(repo)]);
      await tester.enterText(
          find.byKey(const Key('join-code-field')), 'abcd-efgh');
      await tester.pump();
      await tester.tap(find.text('Find quest'));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('shows the quest before anything is joined', (tester) async {
      final repo = await open(tester, _CodeRepo());
      expect(repo.asked, 'ABCDEFGH');
      expect(find.text('Meditate'), findsOneWidget);
      expect(find.textContaining('−25 when missed'), findsOneWidget);
      expect(find.text('Join quest'), findsOneWidget);

      // Another code: the old preview must not be joinable any more.
      await tester.enterText(
          find.byKey(const Key('join-code-field')), 'abcd-efgj');
      await tester.pump();
      expect(find.text('Meditate'), findsNothing);
      expect(find.text('Find quest'), findsOneWidget);
    });

    testWidgets('a closed quest cannot be joined', (tester) async {
      await open(tester, _CodeRepo(refusal: 'This quest has already ended.'));
      expect(find.text('This quest has already ended.'), findsOneWidget);
      expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
    });

    testWidgets('a server without codes gets a readable answer',
        (tester) async {
      await open(
          tester,
          _CodeRepo(
              error: const PostgrestException(
                  message: 'Could not find the function', code: 'PGRST202')));
      expect(
          find.text('Could not look up this code. Try again.'), findsOneWidget);
    });
  });

  // The new surfaces, in every look, at a narrow width and large type.
  for (final type in AppThemeType.values) {
    for (final mode in [AppThemeMode.light, AppThemeMode.dark]) {
      testWidgets('new widgets fit in ${type.name} ${mode.name}',
          (tester) async {
        AppColors.apply(type, mode);
        final momentum = Momentum(
          current: 12,
          best: 40,
          loggedToday: true,
          week: [
            for (var i = 6; i >= 0; i--)
              (
                _today.subtract(Duration(days: i)),
                MomentumDay.values[i % MomentumDay.values.length]
              )
          ],
        );
        for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0)]) {
          await _pump(
            tester,
            Column(children: [
              const MomentumCard(),
              const FriendLeagueSection(),
              QuestCheckInCard(challenge: _quest(), doneToday: false),
              const BadgeShelf(badges: [
                PlayerBadge(
                    icon: Icons.eco_outlined,
                    title: 'First step',
                    hint: 'Log',
                    value: 1,
                    goal: 1),
                PlayerBadge(
                    icon: Icons.handshake_outlined,
                    title: 'Better together',
                    hint: 'Friend',
                    value: 450,
                    goal: 1000),
              ]),
            ]),
            width: width,
            textScale: scale,
            type: type,
            mode: mode,
            overrides: [
              momentumProvider.overrideWith((ref) => momentum),
              friendLeagueProvider.overrideWith((ref) => const FriendLeague([
                    LeagueEntry(
                        userId: 'a',
                        username: 'a_rather_long_username',
                        xp: 3500,
                        activeDays: 7,
                        lastWeekXp: 100),
                    LeagueEntry(
                        userId: 'b',
                        username: 'b',
                        xp: 0,
                        activeDays: 0,
                        lastWeekXp: 0),
                  ])),
            ],
          );
          expect(tester.takeException(), isNull);
          expect(find.text('12-day streak'), findsOneWidget);
          expect(find.text('3500 XP'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
