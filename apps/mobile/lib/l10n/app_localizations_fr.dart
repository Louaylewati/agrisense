// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appName => 'AgriSense';

  @override
  String get appTagline => 'Santé des cultures par l\'IA et conseil d\'experts';

  @override
  String get retry => 'Réessayer';

  @override
  String get cancel => 'Annuler';

  @override
  String get open => 'Ouvrir';

  @override
  String get signOut => 'Se déconnecter';

  @override
  String get openMenu => 'Ouvrir le menu';

  @override
  String get switchTheme => 'Basculer thème clair / sombre';

  @override
  String get navDashboard => 'Tableau de bord';

  @override
  String get navHistory => 'Historique';

  @override
  String get navRequestHistory => 'Historique des demandes';

  @override
  String get navConversations => 'Conversations';

  @override
  String get navChats => 'Messages';

  @override
  String get navProfile => 'Profil';

  @override
  String get navMyProfile => 'Mon profil';

  @override
  String get navSettings => 'Paramètres';

  @override
  String get navNewCheck => 'Analyser une culture';

  @override
  String get navAbout => 'À propos d\'AgriSense';

  @override
  String get aboutBody =>
      'AgriSense aide les agriculteurs à photographier une feuille malade et à recevoir un diagnostic assisté par l\'IA, puis met le cas en relation avec un agronome pour confirmation et conseil.';

  @override
  String get loginTitle => 'Bon retour';

  @override
  String get loginSubtitle =>
      'Connectez-vous pour analyser une culture ou suivre vos demandes.';

  @override
  String get emailLabel => 'E-mail';

  @override
  String get passwordLabel => 'Mot de passe';

  @override
  String get showPassword => 'Afficher le mot de passe';

  @override
  String get hidePassword => 'Masquer le mot de passe';

  @override
  String get signIn => 'Se connecter';

  @override
  String get orDivider => 'ou';

  @override
  String get continueWithGoogle => 'Continuer avec Google';

  @override
  String get noAccount => 'Pas encore de compte ?';

  @override
  String get createOne => 'Créer un compte';

  @override
  String get forgotPassword => 'Mot de passe oublié ?';

  @override
  String get signupSubtitle => 'Créez votre compte agriculteur';

  @override
  String get fullNameLabel => 'Nom complet';

  @override
  String get confirmPasswordLabel => 'Confirmer le mot de passe';

  @override
  String passwordHelper(int min) {
    return 'Au moins $min caractères, avec une lettre et un chiffre';
  }

  @override
  String get createAccount => 'Créer le compte';

  @override
  String get haveAccount => 'J\'ai déjà un compte';

  @override
  String get resetTitle => 'Réinitialiser le mot de passe';

  @override
  String get resetBody =>
      'Saisissez l\'e-mail utilisé à l\'inscription. Nous vous enverrons un lien pour choisir un nouveau mot de passe.';

  @override
  String get resetSend => 'Envoyer le lien';

  @override
  String resetSent(String email) {
    return 'Consultez $email : un lien de réinitialisation est en route.';
  }

  @override
  String get backToSignIn => 'Retour à la connexion';

  @override
  String get validationNameRequired => 'Saisissez votre nom complet';

  @override
  String get validationEmailRequired => 'Saisissez votre e-mail';

  @override
  String get validationEmailInvalid => 'Saisissez une adresse e-mail valide';

  @override
  String get validationPasswordRequired => 'Saisissez votre mot de passe';

  @override
  String validationPasswordShort(int min) {
    return 'Utilisez au moins $min caractères';
  }

  @override
  String get validationPasswordWeak =>
      'Utilisez au moins une lettre et un chiffre';

  @override
  String get validationPasswordMismatch =>
      'Les mots de passe ne correspondent pas';

  @override
  String get validationCropRequired => 'Choisissez la culture';

  @override
  String get validationPhotoRequired =>
      'Ajoutez une photo de la feuille atteinte';

  @override
  String get validationMessageRequired => 'Écrivez d\'abord un message';

  @override
  String validationTooLong(int max) {
    return 'Restez sous $max caractères';
  }

  @override
  String get authErrorInvalidCredentials => 'E-mail ou mot de passe incorrect.';

  @override
  String get authErrorEmailInUse =>
      'Un compte utilise déjà cet e-mail. Connectez-vous plutôt.';

  @override
  String get authErrorWeakPassword =>
      'Ce mot de passe est trop faible. Choisissez-en un plus long.';

  @override
  String get authErrorInvalidEmail => 'Cette adresse e-mail n\'est pas valide.';

  @override
  String get authErrorUserDisabled => 'Ce compte a été désactivé.';

  @override
  String get authErrorTooManyRequests =>
      'Trop de tentatives. Patientez un moment puis réessayez.';

  @override
  String get authErrorNetwork =>
      'Pas de connexion. Vérifiez internet et réessayez.';

  @override
  String get authErrorGoogle =>
      'La connexion Google a échoué. Réessayez ou utilisez votre e-mail.';

  @override
  String get authErrorNotConfigured =>
      'La connexion n\'est pas encore configurée dans cette version (Firebase n\'est pas configuré).';

  @override
  String get authErrorFarmersOnly =>
      'Cette application est réservée aux agriculteurs. Les agronomes et administrateurs utilisent le tableau de bord web AgriSense.';

  @override
  String get authErrorSessionExpired =>
      'Votre session a expiré. Veuillez vous reconnecter.';

  @override
  String get authErrorUnknown => 'La connexion a échoué. Veuillez réessayer.';

  @override
  String get errorNetwork =>
      'Impossible de joindre le serveur AgriSense. Vérifiez votre connexion.';

  @override
  String get errorTimeout =>
      'Le serveur AgriSense met trop de temps à répondre. Réessayez.';

  @override
  String get errorServer =>
      'Le serveur AgriSense a rencontré un problème. Réessayez plus tard.';

  @override
  String get errorPermission =>
      'Vous n\'avez pas l\'autorisation de faire cela.';

  @override
  String get errorNotFound => 'Cet élément est introuvable.';

  @override
  String get errorTooLarge => 'Cette photo est trop volumineuse.';

  @override
  String get errorThrottled =>
      'Trop de tentatives. Patientez un moment puis réessayez.';

  @override
  String get errorUnexpected => 'Le serveur a envoyé une réponse inattendue.';

  @override
  String errorGeneric(int code) {
    return 'Une erreur s\'est produite (erreur $code).';
  }

  @override
  String helloName(String name) {
    return 'Bonjour, $name';
  }

  @override
  String get farmerFallback => 'Agriculteur';

  @override
  String get checkCropTitle => 'Analyser une culture malade';

  @override
  String get checkCropBody =>
      'Photographiez une feuille présentant des symptômes et recevez en quelques secondes un diagnostic assisté par l\'IA. Un agronome le confirme ou le corrige ensuite.';

  @override
  String get startReview => 'Commencer';

  @override
  String get statSubmitted => 'Envoyées';

  @override
  String get statAnalysing => 'En analyse';

  @override
  String get statReviewed => 'Examinées';

  @override
  String get recentSubmissions => 'Demandes récentes';

  @override
  String get viewAll => 'Tout voir';

  @override
  String get noSubmissionsTitle => 'Aucune demande pour l\'instant';

  @override
  String get noSubmissionsRecent => 'Votre première analyse apparaîtra ici.';

  @override
  String get checkCropNow => 'Analyser une culture';

  @override
  String get expertHint =>
      'Une question sur un cas ? Ouvrez-le et touchez « Discuter avec un agronome », ou retrouvez toutes vos discussions dans Messages.';

  @override
  String get statusSubmitted => 'En analyse';

  @override
  String get statusDiagnosed => 'Diagnostiquée';

  @override
  String get statusReviewed => 'Examinée';

  @override
  String get statusClosed => 'Clôturée';

  @override
  String get historyAll => 'Toutes';

  @override
  String get historyEmptyMessage =>
      'Envoyez la photo d\'une feuille pour obtenir un diagnostic assisté par l\'IA et l\'avis d\'un expert.';

  @override
  String get historyFilterEmptyTitle => 'Rien ici';

  @override
  String get historyFilterEmptyMessage =>
      'Aucune de vos demandes n\'a encore ce statut.';

  @override
  String cardVerified(String label) {
    return 'Vérifié par un agronome : $label';
  }

  @override
  String cardPrediction(String label, String confidence) {
    return '$label · confiance $confidence %';
  }

  @override
  String get cardDelayed =>
      'Analyse retardée — un agronome peut quand même l\'examiner';

  @override
  String get cardAnalysing => 'Le modèle analyse votre photo…';

  @override
  String get timeJustNow => 'à l\'instant';

  @override
  String timeMinutesAgo(int n) {
    return 'il y a $n min';
  }

  @override
  String timeHoursAgo(int n) {
    return 'il y a $n h';
  }

  @override
  String timeDaysAgo(int n) {
    return 'il y a $n j';
  }

  @override
  String submissionTitle(int id) {
    return 'Demande n° $id';
  }

  @override
  String get submissionFallbackTitle => 'Demande';

  @override
  String get discussWithAgronomist => 'Discuter avec un agronome';

  @override
  String get bannerAnalysed =>
      'Votre photo a été analysée. Un agronome va examiner le résultat.';

  @override
  String get bannerReceived =>
      'Votre photo a été reçue. Le diagnostic s\'affichera ici dans un instant.';

  @override
  String submittedAt(String date) {
    return 'Envoyée le $date';
  }

  @override
  String get reportedSymptoms => 'Symptômes signalés';

  @override
  String get caseClosedTitle => 'Cas clôturé';

  @override
  String get caseClosedBody =>
      'Ce cas est archivé. Sa conversation reste consultable.';

  @override
  String get aiDiagnosis => 'Diagnostic IA';

  @override
  String confidenceValue(String value) {
    return 'Confiance $value %';
  }

  @override
  String get classProbabilities => 'Probabilités par classe';

  @override
  String get advisory => 'Conseils';

  @override
  String modelVersion(String version) {
    return 'Modèle $version';
  }

  @override
  String get aiDisclaimer =>
      'Le résultat de l\'IA est une aide à la décision. Un agronome peut le confirmer ou le corriger.';

  @override
  String get analysisDelayed => 'Analyse retardée';

  @override
  String get analysingPhoto => 'Analyse de votre photo…';

  @override
  String get analysisDelayedBody =>
      'Le modèle de diagnostic n\'a pas encore pu traiter cette photo. Le serveur réessaie pendant quelques minutes, et un agronome peut relancer l\'analyse ou examiner la photo directement. Vous pouvez lui poser la question ci-dessous.';

  @override
  String get analysingBody =>
      'Le modèle d\'IA diagnostique cette feuille sur le serveur AgriSense. Le résultat apparaît ici automatiquement, généralement en quelques secondes.';

  @override
  String get agronomistReview => 'Avis de l\'agronome';

  @override
  String verdictConfirmed(String name, String label) {
    return '$name a confirmé le diagnostic : $label.';
  }

  @override
  String verdictCorrected(String name, String label) {
    return '$name a corrigé le diagnostic en $label.';
  }

  @override
  String get anAgronomist => 'Un agronome';

  @override
  String get removePhoto => 'Retirer la photo';

  @override
  String get addLeafPhoto => 'Ajouter une photo de feuille';

  @override
  String get takePhoto => 'Prendre une photo';

  @override
  String get takePhotoSubtitle => 'Utiliser l\'appareil photo';

  @override
  String get chooseGallery => 'Choisir dans la galerie';

  @override
  String get chooseGallerySubtitle => 'Sélectionner une image existante';

  @override
  String get changePhoto => 'Changer la photo';

  @override
  String get photoHint => 'Prenez un gros plan net de la feuille atteinte';

  @override
  String get cropDetails => 'Détails de la culture';

  @override
  String get cropLabel => 'Culture';

  @override
  String get regionLabel => 'Région (facultatif)';

  @override
  String get regionHint => 'Choisissez votre région';

  @override
  String get noRegions => 'Aucune région configurée';

  @override
  String get selectCrop => 'Choisissez la culture';

  @override
  String get symptomsLabel => 'Symptômes (facultatif)';

  @override
  String get symptomsHint =>
      'ex. taches jaunes sur les feuilles basses, depuis 5 jours';

  @override
  String get aiNotice =>
      'Les résultats de l\'IA sont une aide à la décision, pas un diagnostic définitif. Un agronome peut examiner le cas et confirmer le résultat.';

  @override
  String get submitForDiagnosis => 'Envoyer pour diagnostic';

  @override
  String get privacyNote =>
      'Votre photo est conservée de façon privée sur le serveur AgriSense. Seuls vous et les agronomes pouvez la voir.';

  @override
  String get uploading => 'Envoi de votre photo…';

  @override
  String get imageUnreadable =>
      'L\'image choisie est illisible. Essayez une autre photo.';

  @override
  String get imageTooLarge =>
      'Cette image dépasse 5 Mo. Choisissez une photo plus petite.';

  @override
  String get pickerFailed =>
      'Impossible d\'ouvrir l\'appareil photo ou la galerie. Vérifiez les autorisations.';

  @override
  String get requestSent =>
      'Demande envoyée. Vous serez notifié quand le diagnostic sera prêt.';

  @override
  String get conversationsIntro =>
      'Vos conversations avec les agronomes, les plus récentes d\'abord.';

  @override
  String get conversationsEmptyTitle => 'Aucune conversation';

  @override
  String get conversationsEmptyMessage =>
      'Chaque analyse envoyée a sa propre conversation avec les agronomes qui l\'examinent.';

  @override
  String get noMessagesYet =>
      'Aucun message. Touchez pour interroger un agronome.';

  @override
  String youPrefix(String body) {
    return 'Vous : $body';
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
  String get chatTitle => 'Conversation du cas';

  @override
  String get chatEmptyTitle => 'Demandez à un agronome';

  @override
  String get chatEmptyBody =>
      'Les agronomes qui examinent ce cas voient vos messages sur leur tableau de bord et répondent ici, généralement sous un jour ouvré.';

  @override
  String get chatSuggestion1 => 'Le diagnostic est-il certain ?';

  @override
  String get chatSuggestion2 => 'Comment dois-je traiter cela ?';

  @override
  String get chatSuggestion3 => 'Dois-je retirer les feuilles atteintes ?';

  @override
  String get chatClosed =>
      'Ce cas est clôturé : la conversation est en lecture seule.';

  @override
  String get chatHint => 'Écrire un message…';

  @override
  String get sendMessage => 'Envoyer le message';

  @override
  String get you => 'Vous';

  @override
  String get agronomist => 'Agronome';

  @override
  String get chatLoadFailed => 'Impossible de charger la conversation.';

  @override
  String get newMessagesArrived => 'Nouvelle réponse de l\'agronome';

  @override
  String get notSignedIn => 'Non connecté';

  @override
  String get farmerAccount => 'Compte agriculteur';

  @override
  String get accountDetails => 'Informations du compte';

  @override
  String get username => 'Nom d\'utilisateur';

  @override
  String get appAndConnection => 'Application et connexion';

  @override
  String get server => 'Serveur';

  @override
  String get version => 'Version';

  @override
  String get profileFootnote =>
      'AgriSense — projet de fin d\'études. Les diagnostics de l\'IA sont une aide à la décision et ne remplacent pas l\'avis d\'un agronome.';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get appearance => 'Apparence';

  @override
  String get themeSystem => 'Système';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get language => 'Langue';

  @override
  String get languageSystem => 'Langue de l\'appareil';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsOn =>
      'Les notifications sont activées : diagnostics, avis et réponses vous sont signalés.';

  @override
  String get notificationsOff =>
      'Les notifications sont désactivées. Autorisez-les pour AgriSense dans les réglages du téléphone.';

  @override
  String get notificationsUnavailable =>
      'Les notifications ne sont pas encore configurées dans cette version.';

  @override
  String get notificationChannelName => 'Suivi des cas';

  @override
  String get notificationChannelDescription =>
      'Diagnostics, avis des agronomes et réponses sur vos cultures.';
}
