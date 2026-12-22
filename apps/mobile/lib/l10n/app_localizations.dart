import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'AgriSense'**
  String get appName;

  /// No description provided for @appTagline.
  ///
  /// In en, this message translates to:
  /// **'AI-powered crop health & expert advisory'**
  String get appTagline;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @openMenu.
  ///
  /// In en, this message translates to:
  /// **'Open menu'**
  String get openMenu;

  /// No description provided for @switchTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch light / dark theme'**
  String get switchTheme;

  /// No description provided for @navDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get navDashboard;

  /// No description provided for @navHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get navHistory;

  /// No description provided for @navRequestHistory.
  ///
  /// In en, this message translates to:
  /// **'Request history'**
  String get navRequestHistory;

  /// No description provided for @navConversations.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get navConversations;

  /// No description provided for @navChats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get navChats;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @navMyProfile.
  ///
  /// In en, this message translates to:
  /// **'My profile'**
  String get navMyProfile;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navNewCheck.
  ///
  /// In en, this message translates to:
  /// **'Check a crop'**
  String get navNewCheck;

  /// No description provided for @navAbout.
  ///
  /// In en, this message translates to:
  /// **'About AgriSense'**
  String get navAbout;

  /// No description provided for @aboutBody.
  ///
  /// In en, this message translates to:
  /// **'AgriSense helps farmers photograph a symptomatic leaf and receive an AI-assisted diagnosis, then connects the case to an agronomist for confirmation and advice.'**
  String get aboutBody;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to check a crop or follow your requests.'**
  String get loginSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @orDivider.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orDivider;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @noAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccount;

  /// No description provided for @createOne.
  ///
  /// In en, this message translates to:
  /// **'Create one'**
  String get createOne;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @signupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create your farmer account'**
  String get signupSubtitle;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullNameLabel;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPasswordLabel;

  /// No description provided for @passwordHelper.
  ///
  /// In en, this message translates to:
  /// **'At least {min} characters, with a letter and a number'**
  String passwordHelper(int min);

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @haveAccount.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get haveAccount;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get resetTitle;

  /// No description provided for @resetBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the email you signed up with. We will send you a link to choose a new password.'**
  String get resetBody;

  /// No description provided for @resetSend.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get resetSend;

  /// No description provided for @resetSent.
  ///
  /// In en, this message translates to:
  /// **'Check {email}: a link to reset your password is on its way.'**
  String resetSent(String email);

  /// No description provided for @backToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get backToSignIn;

  /// No description provided for @validationNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your full name'**
  String get validationNameRequired;

  /// No description provided for @validationEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get validationEmailRequired;

  /// No description provided for @validationEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get validationEmailInvalid;

  /// No description provided for @validationPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get validationPasswordRequired;

  /// No description provided for @validationPasswordShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters'**
  String validationPasswordShort(int min);

  /// No description provided for @validationPasswordWeak.
  ///
  /// In en, this message translates to:
  /// **'Use at least one letter and one number'**
  String get validationPasswordWeak;

  /// No description provided for @validationPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get validationPasswordMismatch;

  /// No description provided for @validationCropRequired.
  ///
  /// In en, this message translates to:
  /// **'Select the crop'**
  String get validationCropRequired;

  /// No description provided for @validationPhotoRequired.
  ///
  /// In en, this message translates to:
  /// **'Add a photo of the affected leaf'**
  String get validationPhotoRequired;

  /// No description provided for @validationMessageRequired.
  ///
  /// In en, this message translates to:
  /// **'Write a message first'**
  String get validationMessageRequired;

  /// No description provided for @validationTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep it under {max} characters'**
  String validationTooLong(int max);

  /// No description provided for @authErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Wrong email or password.'**
  String get authErrorInvalidCredentials;

  /// No description provided for @authErrorEmailInUse.
  ///
  /// In en, this message translates to:
  /// **'An account already uses this email. Sign in instead.'**
  String get authErrorEmailInUse;

  /// No description provided for @authErrorWeakPassword.
  ///
  /// In en, this message translates to:
  /// **'This password is too weak. Choose a longer one.'**
  String get authErrorWeakPassword;

  /// No description provided for @authErrorInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'This email address is not valid.'**
  String get authErrorInvalidEmail;

  /// No description provided for @authErrorUserDisabled.
  ///
  /// In en, this message translates to:
  /// **'This account has been disabled.'**
  String get authErrorUserDisabled;

  /// No description provided for @authErrorTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get authErrorTooManyRequests;

  /// No description provided for @authErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and try again.'**
  String get authErrorNetwork;

  /// No description provided for @authErrorGoogle.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in failed. Try again or use your email.'**
  String get authErrorGoogle;

  /// No description provided for @authErrorNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Sign-in is not set up in this build yet (Firebase is not configured).'**
  String get authErrorNotConfigured;

  /// No description provided for @authErrorFarmersOnly.
  ///
  /// In en, this message translates to:
  /// **'This app is for farmers. Agronomists and admins use the AgriSense web dashboard.'**
  String get authErrorFarmersOnly;

  /// No description provided for @authErrorSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get authErrorSessionExpired;

  /// No description provided for @authErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Please try again.'**
  String get authErrorUnknown;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the AgriSense server. Check your connection.'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The AgriSense server is taking too long to answer. Try again.'**
  String get errorTimeout;

  /// No description provided for @errorServer.
  ///
  /// In en, this message translates to:
  /// **'The AgriSense server ran into a problem. Try again later.'**
  String get errorServer;

  /// No description provided for @errorPermission.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to do that.'**
  String get errorPermission;

  /// No description provided for @errorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This item could not be found.'**
  String get errorNotFound;

  /// No description provided for @errorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That photo is too large to upload.'**
  String get errorTooLarge;

  /// No description provided for @errorThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please wait a moment and try again.'**
  String get errorThrottled;

  /// No description provided for @errorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'The server sent an unexpected response.'**
  String get errorUnexpected;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong (error {code}).'**
  String errorGeneric(int code);

  /// No description provided for @helloName.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String helloName(String name);

  /// No description provided for @farmerFallback.
  ///
  /// In en, this message translates to:
  /// **'Farmer'**
  String get farmerFallback;

  /// No description provided for @checkCropTitle.
  ///
  /// In en, this message translates to:
  /// **'Check a sick crop'**
  String get checkCropTitle;

  /// No description provided for @checkCropBody.
  ///
  /// In en, this message translates to:
  /// **'Photograph a symptomatic leaf and receive an AI-assisted diagnosis in seconds. An agronomist then confirms or corrects it.'**
  String get checkCropBody;

  /// No description provided for @startReview.
  ///
  /// In en, this message translates to:
  /// **'Start a review'**
  String get startReview;

  /// No description provided for @statSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get statSubmitted;

  /// No description provided for @statAnalysing.
  ///
  /// In en, this message translates to:
  /// **'Analysing'**
  String get statAnalysing;

  /// No description provided for @statReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get statReviewed;

  /// No description provided for @recentSubmissions.
  ///
  /// In en, this message translates to:
  /// **'Recent submissions'**
  String get recentSubmissions;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @noSubmissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'No submissions yet'**
  String get noSubmissionsTitle;

  /// No description provided for @noSubmissionsRecent.
  ///
  /// In en, this message translates to:
  /// **'Your first crop check will appear here.'**
  String get noSubmissionsRecent;

  /// No description provided for @checkCropNow.
  ///
  /// In en, this message translates to:
  /// **'Check a crop now'**
  String get checkCropNow;

  /// No description provided for @expertHint.
  ///
  /// In en, this message translates to:
  /// **'Questions about a case? Open it and tap “Discuss with an agronomist”, or find all your chats under Chats.'**
  String get expertHint;

  /// No description provided for @statusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Analysing'**
  String get statusSubmitted;

  /// No description provided for @statusDiagnosed.
  ///
  /// In en, this message translates to:
  /// **'Diagnosed'**
  String get statusDiagnosed;

  /// No description provided for @statusReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get statusReviewed;

  /// No description provided for @statusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get statusClosed;

  /// No description provided for @historyAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get historyAll;

  /// No description provided for @historyEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Submit a leaf photo to get an AI-assisted diagnosis and expert advice.'**
  String get historyEmptyMessage;

  /// No description provided for @historyFilterEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing here'**
  String get historyFilterEmptyTitle;

  /// No description provided for @historyFilterEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'None of your submissions has this status yet.'**
  String get historyFilterEmptyMessage;

  /// No description provided for @cardVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified by an agronomist: {label}'**
  String cardVerified(String label);

  /// No description provided for @cardPrediction.
  ///
  /// In en, this message translates to:
  /// **'{label} · {confidence}% confidence'**
  String cardPrediction(String label, String confidence);

  /// No description provided for @cardDelayed.
  ///
  /// In en, this message translates to:
  /// **'Analysis delayed — an agronomist can still review it'**
  String get cardDelayed;

  /// No description provided for @cardAnalysing.
  ///
  /// In en, this message translates to:
  /// **'The model is analysing your photo…'**
  String get cardAnalysing;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{n} min ago'**
  String timeMinutesAgo(int n);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{n} h ago'**
  String timeHoursAgo(int n);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{n} d ago'**
  String timeDaysAgo(int n);

  /// No description provided for @submissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Submission #{id}'**
  String submissionTitle(int id);

  /// No description provided for @submissionFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Submission'**
  String get submissionFallbackTitle;

  /// No description provided for @discussWithAgronomist.
  ///
  /// In en, this message translates to:
  /// **'Discuss with an agronomist'**
  String get discussWithAgronomist;

  /// No description provided for @bannerAnalysed.
  ///
  /// In en, this message translates to:
  /// **'Your photo was analysed. An agronomist will review the result.'**
  String get bannerAnalysed;

  /// No description provided for @bannerReceived.
  ///
  /// In en, this message translates to:
  /// **'Your photo was received. The diagnosis appears here in a moment.'**
  String get bannerReceived;

  /// No description provided for @submittedAt.
  ///
  /// In en, this message translates to:
  /// **'Submitted {date}'**
  String submittedAt(String date);

  /// No description provided for @reportedSymptoms.
  ///
  /// In en, this message translates to:
  /// **'Reported symptoms'**
  String get reportedSymptoms;

  /// No description provided for @caseClosedTitle.
  ///
  /// In en, this message translates to:
  /// **'Case closed'**
  String get caseClosedTitle;

  /// No description provided for @caseClosedBody.
  ///
  /// In en, this message translates to:
  /// **'This case is archived. Its conversation stays readable.'**
  String get caseClosedBody;

  /// No description provided for @aiDiagnosis.
  ///
  /// In en, this message translates to:
  /// **'AI diagnosis'**
  String get aiDiagnosis;

  /// No description provided for @confidenceValue.
  ///
  /// In en, this message translates to:
  /// **'{value}% confidence'**
  String confidenceValue(String value);

  /// No description provided for @classProbabilities.
  ///
  /// In en, this message translates to:
  /// **'Class probabilities'**
  String get classProbabilities;

  /// No description provided for @advisory.
  ///
  /// In en, this message translates to:
  /// **'Advisory'**
  String get advisory;

  /// No description provided for @modelVersion.
  ///
  /// In en, this message translates to:
  /// **'Model {version}'**
  String modelVersion(String version);

  /// No description provided for @aiDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'AI output is decision support. An agronomist can confirm or correct it.'**
  String get aiDisclaimer;

  /// No description provided for @analysisDelayed.
  ///
  /// In en, this message translates to:
  /// **'Analysis delayed'**
  String get analysisDelayed;

  /// No description provided for @analysingPhoto.
  ///
  /// In en, this message translates to:
  /// **'Analysing your photo…'**
  String get analysingPhoto;

  /// No description provided for @analysisDelayedBody.
  ///
  /// In en, this message translates to:
  /// **'The diagnosis model could not process this photo yet. The server keeps retrying for a few minutes, and an agronomist can run it again or review the photo directly. You can ask them about it below.'**
  String get analysisDelayedBody;

  /// No description provided for @analysingBody.
  ///
  /// In en, this message translates to:
  /// **'The AI model is diagnosing this leaf on the AgriSense server. The result appears here automatically, usually within seconds.'**
  String get analysingBody;

  /// No description provided for @agronomistReview.
  ///
  /// In en, this message translates to:
  /// **'Agronomist review'**
  String get agronomistReview;

  /// No description provided for @verdictConfirmed.
  ///
  /// In en, this message translates to:
  /// **'{name} confirmed the diagnosis: {label}.'**
  String verdictConfirmed(String name, String label);

  /// No description provided for @verdictCorrected.
  ///
  /// In en, this message translates to:
  /// **'{name} corrected the diagnosis to {label}.'**
  String verdictCorrected(String name, String label);

  /// No description provided for @anAgronomist.
  ///
  /// In en, this message translates to:
  /// **'An agronomist'**
  String get anAgronomist;

  /// No description provided for @removePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get removePhoto;

  /// No description provided for @addLeafPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add a leaf photo'**
  String get addLeafPhoto;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @takePhotoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use the phone camera'**
  String get takePhotoSubtitle;

  /// No description provided for @chooseGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseGallery;

  /// No description provided for @chooseGallerySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick an existing picture'**
  String get chooseGallerySubtitle;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @photoHint.
  ///
  /// In en, this message translates to:
  /// **'Take a clear close-up of the affected leaf'**
  String get photoHint;

  /// No description provided for @cropDetails.
  ///
  /// In en, this message translates to:
  /// **'Crop details'**
  String get cropDetails;

  /// No description provided for @cropLabel.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get cropLabel;

  /// No description provided for @regionLabel.
  ///
  /// In en, this message translates to:
  /// **'Region (optional)'**
  String get regionLabel;

  /// No description provided for @regionHint.
  ///
  /// In en, this message translates to:
  /// **'Select your region'**
  String get regionHint;

  /// No description provided for @noRegions.
  ///
  /// In en, this message translates to:
  /// **'No regions configured yet'**
  String get noRegions;

  /// No description provided for @selectCrop.
  ///
  /// In en, this message translates to:
  /// **'Select the crop'**
  String get selectCrop;

  /// No description provided for @symptomsLabel.
  ///
  /// In en, this message translates to:
  /// **'Symptoms (optional)'**
  String get symptomsLabel;

  /// No description provided for @symptomsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. yellow spots on lower leaves, spreading for 5 days'**
  String get symptomsHint;

  /// No description provided for @aiNotice.
  ///
  /// In en, this message translates to:
  /// **'AI results are decision support, not a definitive diagnosis. An agronomist can review the case and confirm the result.'**
  String get aiNotice;

  /// No description provided for @submitForDiagnosis.
  ///
  /// In en, this message translates to:
  /// **'Submit for diagnosis'**
  String get submitForDiagnosis;

  /// No description provided for @privacyNote.
  ///
  /// In en, this message translates to:
  /// **'Your photo is stored privately on the AgriSense server. Only you and the agronomists can see it.'**
  String get privacyNote;

  /// No description provided for @uploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading your leaf photo…'**
  String get uploading;

  /// No description provided for @imageUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The selected image could not be read. Please try another photo.'**
  String get imageUnreadable;

  /// No description provided for @imageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That image is larger than 5 MB. Please choose a smaller photo.'**
  String get imageTooLarge;

  /// No description provided for @pickerFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the camera or gallery. Check app permissions.'**
  String get pickerFailed;

  /// No description provided for @requestSent.
  ///
  /// In en, this message translates to:
  /// **'Request sent. You will be notified when the diagnosis is ready.'**
  String get requestSent;

  /// No description provided for @conversationsIntro.
  ///
  /// In en, this message translates to:
  /// **'Your conversations with the agronomists, latest activity first.'**
  String get conversationsIntro;

  /// No description provided for @conversationsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get conversationsEmptyTitle;

  /// No description provided for @conversationsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Each crop check you submit gets its own conversation with the agronomists who review it.'**
  String get conversationsEmptyMessage;

  /// No description provided for @noMessagesYet.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Tap to ask an agronomist.'**
  String get noMessagesYet;

  /// No description provided for @youPrefix.
  ///
  /// In en, this message translates to:
  /// **'You: {body}'**
  String youPrefix(String body);

  /// No description provided for @messageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}}'**
  String messageCount(int count);

  /// No description provided for @chatTitle.
  ///
  /// In en, this message translates to:
  /// **'Case conversation'**
  String get chatTitle;

  /// No description provided for @chatEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask an agronomist'**
  String get chatEmptyTitle;

  /// No description provided for @chatEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'The agronomists reviewing this case see your messages on their dashboard and reply here, usually within a working day.'**
  String get chatEmptyBody;

  /// No description provided for @chatSuggestion1.
  ///
  /// In en, this message translates to:
  /// **'Is the diagnosis certain?'**
  String get chatSuggestion1;

  /// No description provided for @chatSuggestion2.
  ///
  /// In en, this message translates to:
  /// **'How should I treat this?'**
  String get chatSuggestion2;

  /// No description provided for @chatSuggestion3.
  ///
  /// In en, this message translates to:
  /// **'Should I remove the affected leaves?'**
  String get chatSuggestion3;

  /// No description provided for @chatClosed.
  ///
  /// In en, this message translates to:
  /// **'This case is closed, so the conversation is read-only.'**
  String get chatClosed;

  /// No description provided for @chatHint.
  ///
  /// In en, this message translates to:
  /// **'Write a message…'**
  String get chatHint;

  /// No description provided for @sendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get sendMessage;

  /// No description provided for @you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get you;

  /// No description provided for @agronomist.
  ///
  /// In en, this message translates to:
  /// **'Agronomist'**
  String get agronomist;

  /// No description provided for @chatLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the conversation.'**
  String get chatLoadFailed;

  /// No description provided for @newMessagesArrived.
  ///
  /// In en, this message translates to:
  /// **'New reply from the agronomist'**
  String get newMessagesArrived;

  /// No description provided for @notSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// No description provided for @farmerAccount.
  ///
  /// In en, this message translates to:
  /// **'Farmer account'**
  String get farmerAccount;

  /// No description provided for @accountDetails.
  ///
  /// In en, this message translates to:
  /// **'Account details'**
  String get accountDetails;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @appAndConnection.
  ///
  /// In en, this message translates to:
  /// **'App & connection'**
  String get appAndConnection;

  /// No description provided for @server.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get server;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @profileFootnote.
  ///
  /// In en, this message translates to:
  /// **'AgriSense — final-year capstone project. AI diagnoses are decision support and do not replace an agronomist\'s assessment.'**
  String get profileFootnote;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get languageSystem;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @notificationsOn.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are on. You hear about diagnoses, reviews and replies.'**
  String get notificationsOn;

  /// No description provided for @notificationsOff.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are off. Allow them for AgriSense in your phone settings.'**
  String get notificationsOff;

  /// No description provided for @notificationsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are not set up in this build yet.'**
  String get notificationsUnavailable;

  /// No description provided for @notificationChannelName.
  ///
  /// In en, this message translates to:
  /// **'Case updates'**
  String get notificationChannelName;

  /// No description provided for @notificationChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Diagnoses, agronomist reviews and replies about your crops.'**
  String get notificationChannelDescription;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
