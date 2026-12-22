// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'AgriSense';

  @override
  String get appTagline => 'AI-powered crop health & expert advisory';

  @override
  String get retry => 'Try again';

  @override
  String get cancel => 'Cancel';

  @override
  String get open => 'Open';

  @override
  String get signOut => 'Sign out';

  @override
  String get openMenu => 'Open menu';

  @override
  String get switchTheme => 'Switch light / dark theme';

  @override
  String get navDashboard => 'Dashboard';

  @override
  String get navHistory => 'History';

  @override
  String get navRequestHistory => 'Request history';

  @override
  String get navConversations => 'Conversations';

  @override
  String get navChats => 'Chats';

  @override
  String get navProfile => 'Profile';

  @override
  String get navMyProfile => 'My profile';

  @override
  String get navSettings => 'Settings';

  @override
  String get navNewCheck => 'Check a crop';

  @override
  String get navAbout => 'About AgriSense';

  @override
  String get aboutBody =>
      'AgriSense helps farmers photograph a symptomatic leaf and receive an AI-assisted diagnosis, then connects the case to an agronomist for confirmation and advice.';

  @override
  String get loginTitle => 'Welcome back';

  @override
  String get loginSubtitle =>
      'Sign in to check a crop or follow your requests.';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get signIn => 'Sign in';

  @override
  String get orDivider => 'or';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get noAccount => 'Don\'t have an account?';

  @override
  String get createOne => 'Create one';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get signupSubtitle => 'Create your farmer account';

  @override
  String get fullNameLabel => 'Full name';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String passwordHelper(int min) {
    return 'At least $min characters, with a letter and a number';
  }

  @override
  String get createAccount => 'Create account';

  @override
  String get haveAccount => 'I already have an account';

  @override
  String get resetTitle => 'Reset your password';

  @override
  String get resetBody =>
      'Enter the email you signed up with. We will send you a link to choose a new password.';

  @override
  String get resetSend => 'Send reset link';

  @override
  String resetSent(String email) {
    return 'Check $email: a link to reset your password is on its way.';
  }

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get validationNameRequired => 'Enter your full name';

  @override
  String get validationEmailRequired => 'Enter your email';

  @override
  String get validationEmailInvalid => 'Enter a valid email address';

  @override
  String get validationPasswordRequired => 'Enter your password';

  @override
  String validationPasswordShort(int min) {
    return 'Use at least $min characters';
  }

  @override
  String get validationPasswordWeak => 'Use at least one letter and one number';

  @override
  String get validationPasswordMismatch => 'Passwords do not match';

  @override
  String get validationCropRequired => 'Select the crop';

  @override
  String get validationPhotoRequired => 'Add a photo of the affected leaf';

  @override
  String get validationMessageRequired => 'Write a message first';

  @override
  String validationTooLong(int max) {
    return 'Keep it under $max characters';
  }

  @override
  String get authErrorInvalidCredentials => 'Wrong email or password.';

  @override
  String get authErrorEmailInUse =>
      'An account already uses this email. Sign in instead.';

  @override
  String get authErrorWeakPassword =>
      'This password is too weak. Choose a longer one.';

  @override
  String get authErrorInvalidEmail => 'This email address is not valid.';

  @override
  String get authErrorUserDisabled => 'This account has been disabled.';

  @override
  String get authErrorTooManyRequests =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get authErrorNetwork =>
      'No connection. Check your internet and try again.';

  @override
  String get authErrorGoogle =>
      'Google sign-in failed. Try again or use your email.';

  @override
  String get authErrorNotConfigured =>
      'Sign-in is not set up in this build yet (Firebase is not configured).';

  @override
  String get authErrorFarmersOnly =>
      'This app is for farmers. Agronomists and admins use the AgriSense web dashboard.';

  @override
  String get authErrorSessionExpired =>
      'Your session has expired. Please sign in again.';

  @override
  String get authErrorUnknown => 'Sign-in failed. Please try again.';

  @override
  String get errorNetwork =>
      'Cannot reach the AgriSense server. Check your connection.';

  @override
  String get errorTimeout =>
      'The AgriSense server is taking too long to answer. Try again.';

  @override
  String get errorServer =>
      'The AgriSense server ran into a problem. Try again later.';

  @override
  String get errorPermission => 'You do not have permission to do that.';

  @override
  String get errorNotFound => 'This item could not be found.';

  @override
  String get errorTooLarge => 'That photo is too large to upload.';

  @override
  String get errorThrottled =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get errorUnexpected => 'The server sent an unexpected response.';

  @override
  String errorGeneric(int code) {
    return 'Something went wrong (error $code).';
  }

  @override
  String helloName(String name) {
    return 'Hello, $name';
  }

  @override
  String get farmerFallback => 'Farmer';

  @override
  String get checkCropTitle => 'Check a sick crop';

  @override
  String get checkCropBody =>
      'Photograph a symptomatic leaf and receive an AI-assisted diagnosis in seconds. An agronomist then confirms or corrects it.';

  @override
  String get startReview => 'Start a review';

  @override
  String get statSubmitted => 'Submitted';

  @override
  String get statAnalysing => 'Analysing';

  @override
  String get statReviewed => 'Reviewed';

  @override
  String get recentSubmissions => 'Recent submissions';

  @override
  String get viewAll => 'View all';

  @override
  String get noSubmissionsTitle => 'No submissions yet';

  @override
  String get noSubmissionsRecent => 'Your first crop check will appear here.';

  @override
  String get checkCropNow => 'Check a crop now';

  @override
  String get expertHint =>
      'Questions about a case? Open it and tap “Discuss with an agronomist”, or find all your chats under Chats.';

  @override
  String get statusSubmitted => 'Analysing';

  @override
  String get statusDiagnosed => 'Diagnosed';

  @override
  String get statusReviewed => 'Reviewed';

  @override
  String get statusClosed => 'Closed';

  @override
  String get historyAll => 'All';

  @override
  String get historyEmptyMessage =>
      'Submit a leaf photo to get an AI-assisted diagnosis and expert advice.';

  @override
  String get historyFilterEmptyTitle => 'Nothing here';

  @override
  String get historyFilterEmptyMessage =>
      'None of your submissions has this status yet.';

  @override
  String cardVerified(String label) {
    return 'Verified by an agronomist: $label';
  }

  @override
  String cardPrediction(String label, String confidence) {
    return '$label · $confidence% confidence';
  }

  @override
  String get cardDelayed =>
      'Analysis delayed — an agronomist can still review it';

  @override
  String get cardAnalysing => 'The model is analysing your photo…';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int n) {
    return '$n min ago';
  }

  @override
  String timeHoursAgo(int n) {
    return '$n h ago';
  }

  @override
  String timeDaysAgo(int n) {
    return '$n d ago';
  }

  @override
  String submissionTitle(int id) {
    return 'Submission #$id';
  }

  @override
  String get submissionFallbackTitle => 'Submission';

  @override
  String get discussWithAgronomist => 'Discuss with an agronomist';

  @override
  String get bannerAnalysed =>
      'Your photo was analysed. An agronomist will review the result.';

  @override
  String get bannerReceived =>
      'Your photo was received. The diagnosis appears here in a moment.';

  @override
  String submittedAt(String date) {
    return 'Submitted $date';
  }

  @override
  String get reportedSymptoms => 'Reported symptoms';

  @override
  String get caseClosedTitle => 'Case closed';

  @override
  String get caseClosedBody =>
      'This case is archived. Its conversation stays readable.';

  @override
  String get aiDiagnosis => 'AI diagnosis';

  @override
  String confidenceValue(String value) {
    return '$value% confidence';
  }

  @override
  String get classProbabilities => 'Class probabilities';

  @override
  String get advisory => 'Advisory';

  @override
  String modelVersion(String version) {
    return 'Model $version';
  }

  @override
  String get aiDisclaimer =>
      'AI output is decision support. An agronomist can confirm or correct it.';

  @override
  String get analysisDelayed => 'Analysis delayed';

  @override
  String get analysingPhoto => 'Analysing your photo…';

  @override
  String get analysisDelayedBody =>
      'The diagnosis model could not process this photo yet. The server keeps retrying for a few minutes, and an agronomist can run it again or review the photo directly. You can ask them about it below.';

  @override
  String get analysingBody =>
      'The AI model is diagnosing this leaf on the AgriSense server. The result appears here automatically, usually within seconds.';

  @override
  String get agronomistReview => 'Agronomist review';

  @override
  String verdictConfirmed(String name, String label) {
    return '$name confirmed the diagnosis: $label.';
  }

  @override
  String verdictCorrected(String name, String label) {
    return '$name corrected the diagnosis to $label.';
  }

  @override
  String get anAgronomist => 'An agronomist';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get addLeafPhoto => 'Add a leaf photo';

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get takePhotoSubtitle => 'Use the phone camera';

  @override
  String get chooseGallery => 'Choose from gallery';

  @override
  String get chooseGallerySubtitle => 'Pick an existing picture';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get photoHint => 'Take a clear close-up of the affected leaf';

  @override
  String get cropDetails => 'Crop details';

  @override
  String get cropLabel => 'Crop';

  @override
  String get regionLabel => 'Region (optional)';

  @override
  String get regionHint => 'Select your region';

  @override
  String get noRegions => 'No regions configured yet';

  @override
  String get selectCrop => 'Select the crop';

  @override
  String get symptomsLabel => 'Symptoms (optional)';

  @override
  String get symptomsHint =>
      'e.g. yellow spots on lower leaves, spreading for 5 days';

  @override
  String get aiNotice =>
      'AI results are decision support, not a definitive diagnosis. An agronomist can review the case and confirm the result.';

  @override
  String get submitForDiagnosis => 'Submit for diagnosis';

  @override
  String get privacyNote =>
      'Your photo is stored privately on the AgriSense server. Only you and the agronomists can see it.';

  @override
  String get uploading => 'Uploading your leaf photo…';

  @override
  String get imageUnreadable =>
      'The selected image could not be read. Please try another photo.';

  @override
  String get imageTooLarge =>
      'That image is larger than 5 MB. Please choose a smaller photo.';

  @override
  String get pickerFailed =>
      'Could not open the camera or gallery. Check app permissions.';

  @override
  String get requestSent =>
      'Request sent. You will be notified when the diagnosis is ready.';

  @override
  String get conversationsIntro =>
      'Your conversations with the agronomists, latest activity first.';

  @override
  String get conversationsEmptyTitle => 'No conversations yet';

  @override
  String get conversationsEmptyMessage =>
      'Each crop check you submit gets its own conversation with the agronomists who review it.';

  @override
  String get noMessagesYet => 'No messages yet. Tap to ask an agronomist.';

  @override
  String youPrefix(String body) {
    return 'You: $body';
  }

  @override
  String messageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '1 message',
    );
    return '$_temp0';
  }

  @override
  String get chatTitle => 'Case conversation';

  @override
  String get chatEmptyTitle => 'Ask an agronomist';

  @override
  String get chatEmptyBody =>
      'The agronomists reviewing this case see your messages on their dashboard and reply here, usually within a working day.';

  @override
  String get chatSuggestion1 => 'Is the diagnosis certain?';

  @override
  String get chatSuggestion2 => 'How should I treat this?';

  @override
  String get chatSuggestion3 => 'Should I remove the affected leaves?';

  @override
  String get chatClosed =>
      'This case is closed, so the conversation is read-only.';

  @override
  String get chatHint => 'Write a message…';

  @override
  String get sendMessage => 'Send message';

  @override
  String get you => 'You';

  @override
  String get agronomist => 'Agronomist';

  @override
  String get chatLoadFailed => 'Could not load the conversation.';

  @override
  String get newMessagesArrived => 'New reply from the agronomist';

  @override
  String get notSignedIn => 'Not signed in';

  @override
  String get farmerAccount => 'Farmer account';

  @override
  String get accountDetails => 'Account details';

  @override
  String get username => 'Username';

  @override
  String get appAndConnection => 'App & connection';

  @override
  String get server => 'Server';

  @override
  String get version => 'Version';

  @override
  String get profileFootnote =>
      'AgriSense — final-year capstone project. AI diagnoses are decision support and do not replace an agronomist\'s assessment.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Device language';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsOn =>
      'Push notifications are on. You hear about diagnoses, reviews and replies.';

  @override
  String get notificationsOff =>
      'Push notifications are off. Allow them for AgriSense in your phone settings.';

  @override
  String get notificationsUnavailable =>
      'Push notifications are not set up in this build yet.';

  @override
  String get notificationChannelName => 'Case updates';

  @override
  String get notificationChannelDescription =>
      'Diagnoses, agronomist reviews and replies about your crops.';
}
