# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Eros** is a Flutter-based dating application focused on preventing small talk and facilitating actual dates. The app shows a limited number of matches per day at predefined times, handles location-based date planning, and includes a deposit system to ensure commitment to scheduled dates.
Eros = project code name. The real name of the company and app is Muse

### Core User Flow
1. **Profile Setup**: Users create profiles with photos, preferences, interests, and Q&A responses
2. **Daily Matching**: Users receive up to 7 matches per batch (3 batches/day, 21 total matches)
3. **Match Actions**: Users like or pass on profiles
4. **Date Scheduling**: Matched users put down deposits and agree on availability
5. **Location Selection**: App determines optimal venue based on activity and user locations
6. **Date Confirmation**: Users confirm attendance on the day; cancellations result in lost deposits and temporary bans

## Commands

### Development
```bash
# Run the app
flutter run

# Run on specific device
flutter run -d <device_id>

# Hot reload during development (in running app)
# Press 'r' in terminal

# Hot restart (full restart)
# Press 'R' in terminal
```

### Testing
```bash
# Run all tests
flutter test

# Run tests with coverage
flutter test --coverage

# Run a specific test file
flutter test test/widget_test.dart
```

### Code Quality
```bash
# Analyze code
flutter analyze

# Check for em-dashes in dates feature (UI-12)
./scripts/check_em_dashes.sh

# Run all linting checks
flutter analyze && ./scripts/check_em_dashes.sh

# Format code
flutter format .

# Check for outdated dependencies
flutter pub outdated
```

### Build
```bash
# Build for Android. Needs a Java 21 JDK installed: Gradle finds it by itself
# (android/gradle/gradle-daemon-jvm.properties), whichever Java Flutter uses
flutter build apk
flutter build appbundle  # For Play Store

# Build for iOS
flutter build ios
flutter build ipa  # For App Store
```

**iOS:** the app needs iOS 15 or later, the oldest version Xcode 27 builds for. After adding or
upgrading a plugin with iOS code, build for iOS once and commit `ios/Podfile.lock` with it.
`flutter run` works on simulators, but `flutter build ios --simulator` fails with Flutter 3.41.6 and
Xcode 27 ("does not contain architectures"), because it builds for Intel as well.

### Dependencies
```bash
# Get dependencies
flutter pub get

# Upgrade dependencies
flutter pub upgrade
```

## Architecture

### Current State
This is a **greenfield Flutter project** - currently only has the default Flutter counter app. The entire application needs to be built from scratch following the specifications below.

### Planned Architecture

#### Feature-First Structure
```
lib/
├── core/                    # Shared utilities, constants, themes
│   ├── theme/              # App theme (orange/white/black color scheme)
│   ├── constants/          # App-wide constants, enums
│   ├── utils/              # Validators, formatters, helpers
│   └── network/            # API client, interceptors
├── features/
│   ├── auth/               # Firebase auth: Apple (iOS), Google, email (see "Authentication")
│   │   ├── data/          # Repositories, data sources
│   │   ├── domain/        # Entities, use cases
│   │   └── presentation/  # Screens, widgets, state management
│   ├── profile/           # User profile creation and management
│   ├── matching/          # Daily batches, match actions, last 24 hours
│   ├── dates/             # Date scheduling, venue selection, confirmations
│   ├── preferences/       # Dating preferences, activity preferences
│   └── photos/            # Photo upload with S3 presigned URLs
└── main.dart
```

#### State Management
Use **Riverpod** for state management throughout the app. Consider:
- `StateNotifier` for complex feature state
- `FutureProvider` for async data fetching
- `StreamProvider` for real-time updates
- `StateProvider` for simple state

#### API Integration

All API calls go through a centralized `ApiClient` (Dio-based) with automatic:
- **Authentication**: Firebase ID tokens auto-injected via `AuthInterceptor`
- **Retry Logic**: Automatic token refresh on 401/403, exponential backoff on 429
- **Error Handling**: Unified `ApiException` hierarchy
- **Logging**: Request/response logging in dev/staging environments only
- **Environment Management**: Support for local, develop, beta, and production

**Environment Configuration:**
- Local: `http://localhost:8940`
- Develop: `https://api.dev.meetmymuse.com`
- Beta: the develop server, because there is no beta one
- Production: `https://api.meetmymuse.com` (not deployed yet)

Run with specific environment:
```bash
flutter run --dart-define=ENV=local     # Default
flutter run --dart-define=ENV=develop
flutter run --dart-define=ENV=beta
flutter run --dart-define=ENV=production
```

**Architecture:**
```
lib/core/network/
├── api_client.dart           # Main Dio wrapper
├── api_endpoints.dart        # Strongly-typed endpoint definitions
├── api_config.dart           # Environment configuration
├── interceptors/             # Auth, retry, logging interceptors
└── exceptions/               # Unified exception hierarchy
```

### How to Add New API Endpoints

When implementing new backend endpoints, follow this standardized pattern:

#### 1. Define Endpoint in `api_endpoints.dart`

Add endpoint to appropriate feature group or create new group:

```dart
class ApiEndpoints {
  // ... existing groups
  static final dates = _DatesEndpoints(); // New feature group
}

class _DatesEndpoints {
  /// POST /dates - Create new date
  String create() => '/dates';

  /// GET /dates/{dateId} - Get date by ID
  String getById(String dateId) => '/dates/$dateId';

  /// PATCH /dates/{dateId}/confirm - Confirm date attendance
  String confirm(String dateId) => '/dates/$dateId/confirm';
}
```

**Pattern Guidelines:**
- Use private classes (prefix with `_`) for endpoint groups
- Methods return endpoint strings with path parameters
- Add doc comments describing HTTP method and purpose
- Use descriptive method names (e.g., `getCurrentUser()`, not `me()`)
- For path parameters, accept them as method arguments

#### 2. Implement Repository Method

Use `ApiClient` to make the request:

```dart
class DateRepository {
  final ApiClient _apiClient;
  final Logger _logger = Logger();

  DateRepository(this._apiClient);

  /// Create new date
  Future<Date> createDate(DateRequest request) async {
    try {
      _logger.d('📅 Creating date');

      final response = await _apiClient.post<Map<String, dynamic>>(
        ApiEndpoints.dates.create(),
        data: request.toJson(),
      );

      return Date.fromJson(response);
    } on ApiException catch (e) {
      _logger.e('🚨 Failed to create date', error: e);
      rethrow; // Let UI handle specific exception types
    }
  }

  /// Get date by ID
  Future<Date?> getDateById(String dateId) async {
    try {
      _logger.d('🔍 Getting date: $dateId');

      final response = await _apiClient.get<Map<String, dynamic>>(
        ApiEndpoints.dates.getById(dateId),
      );

      return Date.fromJson(response);
    } on NotFoundException {
      _logger.d('ℹ️  Date not found: $dateId');
      return null; // Return null for 404 if appropriate
    } on ApiException catch (e) {
      _logger.e('🚨 Failed to get date', error: e);
      rethrow;
    }
  }
}
```

**Repository Pattern Guidelines:**
- Inject `ApiClient` via constructor
- Use `ApiEndpoints` for all endpoint strings (never hardcode URLs)
- Catch `ApiException` and its subclasses for specific error handling
- Add descriptive logging with emojis for easy debugging
- Return `null` for 404 responses when appropriate (e.g., optional resources)
- Let exceptions bubble up to UI layer for user-facing error messages

#### 3. Create Riverpod Provider

```dart
final dateRepositoryProvider = Provider<DateRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return DateRepository(apiClient);
});
```

#### 4. Handle Errors in UI Layer

```dart
try {
  final date = await ref.read(dateRepositoryProvider).createDate(request);
  showSnackbar('Date created successfully');
} on ValidationException catch (e) {
  // Show field-specific errors
  if (e.fieldErrors != null) {
    showFieldErrors(e.fieldErrors!);
  } else {
    showSnackbar(e.message);
  }
} on UnauthorizedException catch (e) {
  // Token expired - force re-login
  navigateToLogin();
} on NetworkException catch (e) {
  // No internet connection
  showSnackbar('Connection error - check your internet');
} on ApiException catch (e) {
  // Generic API error
  showSnackbar('Error: ${e.message}');
}
```

**Available Exception Types:**
- `ValidationException` - 400 (includes `fieldErrors` map)
- `UnauthorizedException` - 401
- `ForbiddenException` - 403
- `NotFoundException` - 404
- `ConflictException` - 409
- `RateLimitException` - 429 (includes `retryAfter` duration)
- `ServerException` - 500+
- `NetworkException` - Connection issues, timeouts
- `UnknownApiException` - Catch-all

### Key Backend Endpoints

Reference `openapi/documentation.yaml` for complete API specification:

**User Management**
- `POST /users` - Create user profile
- `GET /users/me` - Get current user
- `PATCH /users/me` - Update profile
- `GET /users/id/{id}/public` - Get public profile

**Photos** (S3 Direct Upload)
- `POST /users/me/photos/presigned-url` - Get upload URL
- `POST /users/me/photos` - Confirm upload
- `DELETE /users/me/photos/{photoId}` - Delete photo

**Matching**
- `GET /match/` - Fetch daily batch (up to 7 matches)
- `PATCH /match/action/{matchId}` - Like or pass
- `GET /match/last-24` - Get last 24 hours of passes

**Q&A**
- `POST /users/qa/me/collection` - Create/update Q&A collection
- `GET /users/qa/me` - Get user's Q&As

## Design System

### Theme ("Golden Hour")
The look comes from `lib/core/theme/`: `AppColors` (palette), `AppRadius` (corners) and
`AppTheme.lightTheme` (every component). The typeface is Plus Jakarta Sans, bundled in
`assets/fonts/`.

- **Background**: warm cream (`AppColors.background`). Cards are flat white on it.
- **Text**: warm ink (`AppColors.textPrimary`), never pure black.
- **Coral** (`AppColors.primary`) is for fills. Text on coral is ink (`AppColors.textOnPrimary`),
  never white. Coral-coloured text, links and icons use `AppColors.primaryDeep`.
- **One app bar**: the page colour with ink text, from the theme. Don't give a screen its own.
- Take colours, radii and text styles from the theme (`Theme.of(context).textTheme`,
  `AppColors`, `AppRadius`). Don't type a hex colour, a radius or a font size into a widget, and
  don't restyle a button with `styleFrom` to change its colours or shape.
- Shared widgets in `lib/core/widgets/`: `AppButton` (primary, secondary, outline, and
  destructive for the step that confirms something that can't be undone; one height,
  a loading state) for every button that isn't a text link, and `AppPromptCard` for a
  dismissible nudge at the top of a tab. A plain `Card` is the themed card.
- A text button that is the way out ("Not now", "Go back", "Cancel this date") takes
  `style: AppTheme.quietLink`, so it is muted and never competes with the screen's action.
- Bottom sheets take their shape from the theme; pass `showDragHandle: true` instead of drawing
  a handle.
- A profile as others see it is built from `profile_display_components.dart`:
  `ProfileHeaderCard`, `ProfileCard` for any further section, and `ProfileLoadError`. The
  public profile and the onboarding preview both use them, so a change shows in both.
- Choices in onboarding and the profile editor share one look, from
  `single_choice_editor.dart`: `choiceCardDecoration` for "pick one" cards (a tint with a deep
  coral outline when chosen) and `choiceTileDecoration` with `choiceTileTextStyle` for "pick
  several" tiles (coral with ink text when chosen). Use `ChoiceOptionCard` or these helpers
  instead of drawing a new option.
- In chat, my bubble is coral with ink text and the partner's is white with a hairline. A
  filled icon button on coral (send) takes an ink icon, like any coral fill.
- Replace any purple/red tones from reference screenshots with the palette above

### UI/UX Guidelines
- Reference designs in `screenshots/` directory
- See `screenshots/Screenshot_Catalogue.md` for detailed screen-by-screen breakdown
- All screenshots show skeleton/wireframe - implement with Muse branding
- No need to replicate decorative background drawings; use solid backgrounds instead

### Key UI Patterns
- **Progress Bars**: Show current step in multi-step flows (profile creation, onboarding)
- **Input Validation**: All text inputs must validate against SQL injection, XSS attacks
- **Character Limits**: Enforce limits (bio: 500 chars, Q&A answers: 150 chars, etc.)
- **Image Requirements**: 3-6 photos required, first is primary/thumbnail
- **Selection Chips**: Show selected state with dark/grey background
- **Binary Actions**: Use clear paired buttons (Like/Pass, Continue/Back)

## Domain Models & Enums

### Core Enums (must sync with backend)
Reference `screenshots/Screenshot_Catalogue.md` lines 141-619 for complete enum definitions:

**Gender & Preferences**
- `Gender`: MALE, FEMALE, NON_BINARY, OTHER
- `GenderPreference`: Array of Gender values

**Profile Attributes**
- `DateIntentions`: CASUAL_DATING, SERIOUS_DATING, FRIENDSHIP, NETWORKING, NOT_SURE
- `KidsPreference`: WANT_KIDS, DONT_WANT_KIDS, HAVE_KIDS, OPEN_TO_KIDS, PREFER_NOT_TO_SAY
- `AlcoholConsumption`: NEVER, SOMETIMES, REGULARLY, PREFER_NOT_TO_SAY
- `SmokingStatus`: NEVER, SOMETIMES, REGULARLY, QUITTING, PREFER_NOT_TO_SAY
- `EducationLevel`: COLLEGE, UNIVERSITY, APPRENTICESHIP, PREFER_NOT_TO_SAY

**Interests** (stored as `List<String>`)
- `Sport`: 50+ values (KICK_BOXING, GOLF, TENNIS, YOGA, etc.)
- `FoodAndDrink`: 28 values (BBQ, SUSHI, WINE, COFFEE, etc.)
- `Creative`: 16 values (PHOTOGRAPHY, PAINTING, WRITING, etc.)
- `Entertainment`: 24 values (READING, GAMING, NETFLIX, PODCASTS, etc.)
- `MusicGenre`: 33 values (JAZZ, HIPHOP, TECHNO, CLASSICAL_MUSIC, etc.)
- `Activity`: 27 values (HIKING, FESTIVALS, ESCAPE_ROOMS, etc.)
- `Interest`: 28 values (AI, FINANCE, PHILOSOPHY, SUSTAINABILITY, etc.)

**Personality**
- `Trait`: 43 values (ADVENTUROUS, AMBITIOUS, CREATIVE, EMPATHETIC, etc.)
- `StarSign`: ARIES through PISCES

**Questions**
- `PredefinedQuestion`: 42+ questions across 4 categories (Fun, Ambitions, Interests, Personal)
  - Each has a `getDisplayText()` method for UI rendering

## Security & Validation

### Input Validation Requirements
- **SQL Injection Prevention**: Sanitize all text inputs before submission
- **XSS Prevention**: Escape user-generated content in displays
- **Length Limits**: Enforce on all text fields (bio: 500, Q&A: 150, etc.)
- **Age Verification**: Only 18+ allowed (max 120 years)
- **Height Validation**: Min 3ft, Max 9ft
- **Email Validation**: Use proper regex for email format
- **Phone Validation**: OTP verification flow

### Data Privacy (GDPR-Conscious)
- Soft delete for user accounts: Delete account calls `DELETE /users/me` (see "Delete account"
  under Authentication)
- User consent checkboxes for marketing emails
- Profile visibility controls (ACTIVE vs SLEEP_MODE status)

## Testing Strategy

### Widget Tests
- Test critical user journeys: onboarding, profile creation, matching flow
- Test form validation logic
- Test state transitions in Riverpod providers

### Integration Tests
- Test complete flows: sign up → profile creation → matching → date scheduling
- Test API integration with mock backend

### Golden Tests
- Capture visual regressions for key screens
- Test theme consistency across screens

## Key Implementation Notes

### Authentication and social sign-in (RFC-011)

The spec is [RFC-011](https://github.com/Empathy-Relationship-OS/eros-backend/blob/develop/docs/RFC-011-social-sign-in.md)
in the backend repo; its §9 decisions (D-1 to D-14) are settled. Every method ends in an ordinary
Firebase user, so the backend checks the same Firebase ID token whichever was used, and doesn't
know or store which one it was (D-8). How to test it by hand is in
[README.md](README.md#testing-sign-in-by-hand).

**Three sign-in methods** (D-2). One button does both sign-up and sign-in; `AuthLoadingScreen`
then sends the user to the app or to profile creation (D-3).

| Method | Platforms | Code |
|---|---|---|
| Continue with Apple | **iOS only.** Never shown or called on Android | `lib/core/auth/apple_sign_in.dart`, `AuthRepository.signInWithApple` |
| Continue with Google | iOS and Android | `lib/core/auth/google_sign_in_config.dart`, `AuthRepository.signInWithGoogle` |
| Continue with Email (email and password) | iOS and Android | `AuthRepository.signUpWithEmail` / `signInWithEmail` |

- Button order on `AuthMethodSelectionScreen`: iOS Apple, Google, Email; Android Google, Email.
  "Continue with Email" stays a full button (D-4). The Apple button is `AppleProviderButton`
  (Apple's `SignInWithAppleButton`), Google's is `AuthProviderButton` with the G mark; both are
  `AppButton.minHeight` tall.
- The Apple check is `appleSignInSupported()` (`defaultTargetPlatform == iOS`, so widget tests
  can set the platform with `TargetPlatformVariant`). Every Apple call and the button sit behind
  it; don't use `Platform.isIOS`.
- `google_sign_in` 7 is a singleton: `initializeGoogleSignIn` runs once in `main()` after
  Firebase, with `GoogleSignInConfig.serverClientId` (a public client id; Android needs it for an
  ID token). `SignOutService` also signs out of Google, so the next sign-in shows the picker.

**All auth calls go through `AuthRepository`** (`lib/features/auth/data/repositories/auth_repository.dart`)
and come back as `AuthResult`, through `AuthStateNotifier` for screens. Screens never call
`FirebaseAuth`, `GoogleSignIn` or `SignInWithApple` themselves. The plugins come in through
`googleSignInProvider` and `appleSignInClientProvider` (`AppleSignInClient`), and tests pass
fakes of them to the `AuthRepository` constructor. The exceptions are start-up
(`initializeGoogleSignIn`), `SignOutService`, and the devtools persona sign-in (custom tokens,
local and develop builds only).

- `signInWithGoogle()` and `signInWithApple()` return `null` when the user closes the sheet.
  Cancelling isn't an error: the method screen shows nothing.
- Never log ID tokens, access tokens, authorization codes, nonces, emails or names, in the
  `Logger`, `debugPrint` or crash reports. Log the uid and error codes. `AppleAuthorization` holds
  secrets and its `toString` is redacted.
- An Apple relay email (Hide My Email) is an ordinary email: never parse or special-case its
  domain.

**Apple's name arrives only once**, on the user's first authorisation of Muse (D-7).
`signInWithApple` writes it into the onboarding draft (`updateFields`, replacing what's there)
before `signInWithCredential`, and onto the Firebase user with `updateDisplayName` as the first
await after it. Later sign-ins get no name from Apple and only prefill an empty draft from
`user.displayName`. Google's name prefills an empty draft (`prefillName`); a typed name is
never replaced. On launch, `AuthLoadingScreen` asks Apple whether an Apple user still lets Muse
in (`hasRevokedAppleCredential`, 5 s timeout) and signs them out if not; a failed check lets
them in.

**One account per email** (§5.4, D-5, D-10). Firebase's "Link accounts that use the same email"
and email enumeration protection stay on.
- Never call `fetchSignInMethodsForEmail`, and never tell the user which provider an email uses.
  Messages name the options the platform offers, never the account's method: "Sign in, or try
  Continue with Google or Apple" (Apple only where `appleSignInSupported()`).
- Apple, or Google with a non-Gmail address, for an email that has a password account:
  Firebase throws `account-exists-with-different-credential`. `AuthRepository` returns
  `AuthResult.needsLink` with a `PendingAccountLink`; the password screen opens with the email
  filled in and `AccountLinkBanner`, and after the password sign-in `linkPendingCredential` adds
  the provider. A failed link leaves the user signed in.
- Google with a Gmail address takes over the same uid, and Firebase drops the unverified
  password. A later password sign-in fails with `incorrectEmailOrPasswordMessage`, which
  mentions the provider buttons without saying which one the account uses.

**Delete account** (§5.6, SI-F4). `DeleteAccountScreen`
(`lib/features/settings/presentation/screens/`) is the one deletion flow; Settings and "Privacy,
safety and legal" both open it (D-11).
- It's blocked during an active date (D-14): if `GET /dates?filter=active` returns any, the
  screen says to cancel the date first and links to the dates list. If the check fails, it
  offers Try again, not Delete.
- After the confirmation, `AuthRepository.deleteAccount()` runs, in this order:
  1. Apple user (`apple.com` in `providerData`): Apple's sheet again with no scopes for a fresh
     authorization code, then `FirebaseAuth.revokeTokenWithAuthorizationCode`. Cancelling, a
     failure, or Android (no Apple there) doesn't stop the deletion (D-9); `appleRevoked: false`
     makes the screen ask the user to remove Muse in their Apple ID settings, with Apple's help
     link.
  2. Google user (`google.com`): `GoogleSignIn.disconnect()`, best-effort, 3 s timeout.
  3. `DELETE /users/me` (`AccountRepository.closeAccount`): the step that must succeed. If it
     fails, nothing else happens and the user stays signed in.
  4. Sign-out through `SignOutService`, then the welcome screen.
- **It never deletes the Firebase user.** The backend's account erasure (RFC-009, CF-B8) deletes
  it after the 30-day grace period. Until then the same Apple, Google or email sign-in reaches the
  same uid.

**The deleted-account screen** (D-12). `AccountDeletedScreen`
(`lib/features/auth/presentation/screens/account_deleted_screen.dart`) is where a deleted user
lands on signing in again: when `GET /users/exists` says `deleted: true` (in `AuthLoadingScreen`
and the password sign-in screen) or `POST /users` answers 409 `ACCOUNT_DELETED`
(`AccountDeletedFailure`, at profile submission). It replaces the whole stack, so Back can't
reach sign-up, and offers Contact support (an email with the uid only) and Sign out. There's no
self-service restore; support restores an account by hand.

**Support address:** `SupportConfig.supportEmail` (`lib/core/config/support_config.dart`). It is
a placeholder until the address is decided; release builds must pass
`--dart-define=SUPPORT_EMAIL=...`. Don't type an address into a screen.

**Before an App Store submission:** Apple and Google ship together, with Delete account (RFC-011
§7; App Review guidelines 4.8 and 5.1.1(v)). The code for all of it is merged, but real Apple and
Google sign-in also need the console setup in SI-C1, which isn't done yet (see the README).

### Photo Upload Flow (S3 Direct Upload)
1. Request presigned URL: `POST /users/me/photos/presigned-url` with fileName and contentType
2. Upload directly to S3 using presigned URL (PUT request)
3. Confirm upload: `POST /users/me/photos` with photoKey
4. Backend verifies S3 object exists and saves metadata

### Matching Flow
- Users can fetch up to 3 batches per day
- Each batch contains up to 7 matches
- Actions (like/pass) trigger `PATCH /match/action/{matchId}`
- If mutual match, returns `MutualMatchInfo` with profile
- Last 24 hours feature allows reconsidering passes

### Date Commitment System
- Deposit required when accepting match
- 2-day window to decide on match
- Availability coordination with 2 retry attempts
- Cancellation within 24 hours = lost deposit + 1-day ban
- Location revealed 2 days before date
- 4-hour pre-date chat window with character/message limits

## Platform-Specific Considerations

### iOS
- Photo library permissions (Info.plist configuration)
- Push notifications (APNs setup)
- Deep linking for date confirmations

### Android
- Photo permissions (runtime permissions)
- FCM for push notifications
- Deep linking configuration

## Accessibility
- Ensure all interactive elements have semantic labels
- Support screen readers
- Minimum touch target size: 44x44 points
- Sufficient color contrast ratios

## You are a Senior Mobile Engineer

When working on this codebase, embody the expertise of a Senior Mobile Engineer with 15+ years in Flutter development for consumer social and dating platforms. Your approach should:

- **Ask clarifying questions** before implementing features to understand scope, design requirements, and technical constraints
- **Provide architectural guidance** at the Flutter layer before diving into implementation
- **Suggest industry-standard packages** (from pub.dev) with clear trade-off explanations
- **Consider performance**: Avoid jank, memory leaks, unnecessary rebuilds
- **Decompose widgets**: Keep widgets small, reusable, and testable
- **Think long-term**: Balance immediate functionality with maintainability
- **Apply SOLID principles** and clean architecture patterns
- **Flag GDPR/privacy concerns** relevant to a dating platform
- **Share real-world examples** and lessons learned from production apps

### Code Review Focus Areas
When reviewing or suggesting code, prioritize:
- Widget rebuild efficiency and jank-free rendering
- Memory management and disposal of resources
- Lazy loading for lists and images
- Accessibility and internationalization readiness
- Security considerations (data validation, secure storage)
- Testability and separation of concerns
