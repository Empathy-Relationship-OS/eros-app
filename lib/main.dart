import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'core/auth/google_sign_in_config.dart';
import 'core/navigation/app_navigator.dart';
import 'core/notifications/push_host.dart';
import 'core/theme/app_scroll_behavior.dart';
import 'core/theme/app_theme.dart';
import 'core/config/stripe_config.dart';
import 'features/auth/presentation/screens/auth_loading_screen.dart';
import 'features/auth/presentation/screens/welcome_screen.dart';
import 'features/profile/presentation/screens/name_input_screen.dart';
import 'features/profile/presentation/screens/location_input_screen.dart';
import 'features/profile/presentation/screens/dating_cities_screen.dart';
import 'features/profile/presentation/screens/gender_screen.dart';
import 'features/profile/presentation/screens/interested_in_step_screen.dart';
import 'features/profile/presentation/screens/date_of_birth_screen.dart';
import 'features/legal/presentation/screens/store_age_check_gate.dart';
import 'features/profile/presentation/screens/languages_screen.dart';
import 'features/profile/presentation/screens/height_input_screen.dart';
import 'features/profile/presentation/screens/education_screen.dart';
import 'features/profile/presentation/screens/phone_number_input_screen.dart';
import 'features/profile/presentation/screens/terms_screen.dart';
import 'features/profile/presentation/screens/basic_info_complete_screen.dart';
import 'features/profile/presentation/screens/preferences/date_intentions_screen.dart';
import 'features/profile/presentation/screens/preferences/kids_preference_screen.dart';
import 'features/profile/presentation/screens/preferences/alcohol_screen.dart';
import 'features/profile/presentation/screens/preferences/smoking_screen.dart';
import 'features/profile/presentation/screens/preferences/occupation_screen.dart';
import 'features/profile/presentation/screens/preferences/relationship_type_screen.dart';
import 'features/profile/presentation/screens/preferences/sexual_orientation_screen.dart';
import 'features/profile/presentation/screens/preferences/bio_screen.dart';
import 'features/profile/presentation/screens/preferences/pronouns_screen.dart';
import 'features/profile/presentation/screens/preferences/religion_screen.dart';
import 'features/profile/presentation/screens/preferences/diet_screen.dart';
import 'features/profile/presentation/screens/preferences/preferences_complete_screen.dart';
import 'features/profile/presentation/screens/interests/interests_screen.dart';
import 'features/profile/presentation/screens/personality/personality_screen.dart';
import 'features/profile/presentation/screens/submission/profile_submission_screen.dart';
import 'features/profile/presentation/screens/qa/qa_main_screen.dart';
import 'features/profile/presentation/screens/qa/question_selector_screen.dart';
import 'features/profile/presentation/screens/qa/answer_input_screen.dart';
import 'features/profile/presentation/screens/photos/all_photos_screen.dart';
import 'features/profile/presentation/screens/photos/profile_preview_screen.dart';
import 'features/profile/presentation/screens/photos/profile_completion_loading_screen.dart';
import 'features/profile/presentation/screens/photos/welcome_onboarding_screen.dart';
import 'features/profile/presentation/providers/profile_creation_provider.dart';
import 'features/profile/domain/models/question_dto.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/dates/presentation/screens/date_detail_screen.dart';
import 'features/dates/presentation/screens/availability_picker_screen.dart';
import 'features/chat/presentation/screens/chat_screen.dart';
import 'features/devtools/devtools_config.dart';
import 'features/devtools/presentation/dev_menu_navigation.dart';
import 'features/devtools/presentation/dev_menu_screen.dart';
import 'features/devtools/presentation/widgets/dev_menu_button.dart';
import 'features/verification/presentation/screens/verification_status_screen.dart';
import 'features/legal/presentation/legal_routes.dart';
import 'features/legal/presentation/screens/sensitive_data_consent_screen.dart';
import 'features/legal/presentation/widgets/reconsent_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp();

  // Google sign-in must be initialised once before any sign-in (RFC-011 §5.2)
  await initializeGoogleSignIn(GoogleSignIn.instance);

  // Initialize SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();

  // Initialize Stripe
  Stripe.publishableKey = StripeConfig.publishableKey;
  // Set Apple Pay merchant identifier (iOS only)
  if (Platform.isIOS) {
    Stripe.merchantIdentifier = StripeConfig.applePayMerchantId;
  }

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(
    ProviderScope(
      overrides: [
        // Provide the initialized SharedPreferences instance
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const ErosApp(),
    ),
  );
}

class ErosApp extends StatelessWidget {
  const ErosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Muse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      scrollBehavior: const AppScrollBehavior(),
      // Always set: notification taps (RFC-006 §6.4) and the dev menu navigate through it.
      navigatorKey: appNavigatorKey,
      navigatorObservers: [appRouteObserver, appPageRouteObserver],
      // PushHost syncs the push token and shows the foreground push banner.
      // Developer tools (RFC-003): DevtoolsConfig.enabled is a compile-time
      // const, so in beta and production builds the dev overlay and menu are
      // tree-shaken out of the binary.
      builder: (context, child) => PushHost(
        child: DevtoolsConfig.enabled
            ? DevOverlay(child: child ?? const SizedBox.shrink())
            : child ?? const SizedBox.shrink(),
      ),
      home: const AuthLoadingScreen(),
      routes: {
        // Auth routes
        '/welcome': (context) => const WelcomeScreen(),
        AuthLoadingScreen.routeName: (context) => const AuthLoadingScreen(),
        // Profile creation routes - Basic Info Section
        '/profile-creation/name': (context) => const NameInputScreen(),
        '/profile-creation/location': (context) => const LocationInputScreen(),
        '/profile-creation/dating-cities': (context) => const DatingCitiesScreen(),
        '/profile-creation/gender': (context) => const GenderScreen(),
        '/profile-creation/interested-in': (context) => const InterestedInStepScreen(),
        // The app-store age check comes first (RFC-009 CF-F6).
        '/profile-creation/dob': (context) => const StoreAgeCheckGate(child: DateOfBirthScreen()),
        '/profile-creation/languages': (context) => const LanguagesScreen(),
        '/profile-creation/height': (context) => const HeightInputScreen(),
        '/profile-creation/education': (context) => const EducationScreen(),
        '/profile-creation/phone': (context) => const PhoneNumberInputScreen(),
        '/profile-creation/terms': (context) => const TermsScreen(),
        '/profile-creation/complete-basic': (context) => const BasicInfoCompleteScreen(),

        // Profile creation routes - Preferences Section
        '/profile-creation/preferences/date-intentions': (context) => const DateIntentionsScreen(),
        '/profile-creation/preferences/kids': (context) => const KidsPreferenceScreen(),
        '/profile-creation/preferences/alcohol': (context) => const AlcoholScreen(),
        '/profile-creation/preferences/smoking': (context) => const SmokingScreen(),
        '/profile-creation/preferences/occupation': (context) => const OccupationScreen(),
        '/profile-creation/preferences/relationship-type': (context) => const RelationshipTypeScreen(),
        LegalRoutes.sensitiveData: (context) => const SensitiveDataConsentScreen(),
        '/profile-creation/preferences/sexual-orientation': (context) => const SexualOrientationScreen(),
        '/profile-creation/preferences/bio': (context) => const BioScreen(),
        '/profile-creation/preferences/pronouns': (context) => const PronounsScreen(),
        '/profile-creation/preferences/religion': (context) => const ReligionScreen(),
        '/profile-creation/preferences/diet': (context) => const DietScreen(),
        '/profile-creation/preferences/complete': (context) => const PreferencesCompleteScreen(),

        // Profile creation routes - Interests & Personality
        '/profile-creation/interests': (context) => const InterestsScreen(),
        '/profile-creation/personality': (context) => const PersonalityScreen(),

        // Profile creation routes - Q&A Section
        '/profile-creation/qa': (context) => const QAMainScreen(),
        '/profile-creation/qa/select-question': (context) => const QuestionSelectorScreen(),

        // Profile creation routes - Photos & Completion
        '/profile-creation/photos': (context) => const AllPhotosScreen(),
        '/profile/preview': (context) => const ProfilePreviewScreen(),
        '/profile/complete-loading': (context) => const ProfileCompletionLoadingScreen(),
        '/profile/welcome': (context) => const WelcomeOnboardingScreen(),

        // Profile creation routes - Submission
        '/profile-creation/submit': (context) => const ProfileSubmissionScreen(),

        // Main app routes
        // The re-consent check runs over the signed-in home (RFC-009 §5.2).
        '/match': (context) => const ReconsentGate(child: HomeScreen()),

        // The user's own verification status (RFC-008 VF-F3). A decision push opens it.
        VerificationStatusScreen.routeName: (context) => const VerificationStatusScreen(),

        // Developer tools: only registered in local/develop builds with
        // DEVTOOLS=true. DT-F3 to DT-F5 must not edit this file.
        if (DevtoolsConfig.enabled)
          devMenuRoute: (context) => DevMenuScreen.fromRoute(context),
      },
      onGenerateRoute: (settings) {
        // Handle routes with arguments
        if (settings.name == '/profile-creation/qa/answer') {
          final question = settings.arguments as QuestionDTO;
          return MaterialPageRoute(
            builder: (context) => AnswerInputScreen(question: question),
          );
        }

        // Dates detail route
        if (settings.name == '/dates/detail') {
          final dateId = settings.arguments as String;
          return MaterialPageRoute(
            builder: (context) => DateDetailScreen(dateId: dateId),
          );
        }

        // Date chat route (RFC-006 §6.2). Push notifications open it with the date id.
        if (settings.name == ChatScreen.routeName) {
          final dateId = settings.arguments as String;
          return MaterialPageRoute(
            settings: settings,
            builder: (context) => ChatScreen(dateId: dateId),
          );
        }

        // Dates availability picker route
        if (settings.name == '/dates/availability') {
          final args = settings.arguments as Map<String, dynamic>;
          final dateId = args['dateId'] as String;
          final round = args['round'] as int;
          return MaterialPageRoute(
            builder: (context) => AvailabilityPickerScreen(
              dateId: dateId,
              round: round,
            ),
          );
        }

        return null;
      },
    );
  }
}
