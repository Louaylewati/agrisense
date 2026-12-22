// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'AgriSense';

  @override
  String get appTagline => 'صحة المحاصيل بالذكاء الاصطناعي واستشارة الخبراء';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get cancel => 'إلغاء';

  @override
  String get open => 'فتح';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get openMenu => 'فتح القائمة';

  @override
  String get switchTheme => 'التبديل بين الوضع الفاتح والداكن';

  @override
  String get navDashboard => 'الرئيسية';

  @override
  String get navHistory => 'السجل';

  @override
  String get navRequestHistory => 'سجل الطلبات';

  @override
  String get navConversations => 'المحادثات';

  @override
  String get navChats => 'الرسائل';

  @override
  String get navProfile => 'الملف';

  @override
  String get navMyProfile => 'ملفي الشخصي';

  @override
  String get navSettings => 'الإعدادات';

  @override
  String get navNewCheck => 'فحص محصول';

  @override
  String get navAbout => 'حول AgriSense';

  @override
  String get aboutBody =>
      'يساعد AgriSense المزارعين على تصوير ورقة مصابة والحصول على تشخيص بمساعدة الذكاء الاصطناعي، ثم يحيل الحالة إلى مهندس زراعي للتأكيد والنصح.';

  @override
  String get loginTitle => 'مرحبًا بعودتك';

  @override
  String get loginSubtitle => 'سجّل الدخول لفحص محصول أو متابعة طلباتك.';

  @override
  String get emailLabel => 'البريد الإلكتروني';

  @override
  String get passwordLabel => 'كلمة المرور';

  @override
  String get showPassword => 'إظهار كلمة المرور';

  @override
  String get hidePassword => 'إخفاء كلمة المرور';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get orDivider => 'أو';

  @override
  String get continueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get noAccount => 'ليس لديك حساب؟';

  @override
  String get createOne => 'أنشئ حسابًا';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get signupSubtitle => 'أنشئ حساب المزارع الخاص بك';

  @override
  String get fullNameLabel => 'الاسم الكامل';

  @override
  String get confirmPasswordLabel => 'تأكيد كلمة المرور';

  @override
  String passwordHelper(int min) {
    return '$min أحرف على الأقل، تتضمن حرفًا ورقمًا';
  }

  @override
  String get createAccount => 'إنشاء الحساب';

  @override
  String get haveAccount => 'لدي حساب بالفعل';

  @override
  String get resetTitle => 'إعادة تعيين كلمة المرور';

  @override
  String get resetBody =>
      'أدخل البريد الإلكتروني الذي سجّلت به. سنرسل لك رابطًا لاختيار كلمة مرور جديدة.';

  @override
  String get resetSend => 'إرسال الرابط';

  @override
  String resetSent(String email) {
    return 'تفقّد $email: رابط إعادة تعيين كلمة المرور في الطريق.';
  }

  @override
  String get backToSignIn => 'العودة إلى تسجيل الدخول';

  @override
  String get validationNameRequired => 'أدخل اسمك الكامل';

  @override
  String get validationEmailRequired => 'أدخل بريدك الإلكتروني';

  @override
  String get validationEmailInvalid => 'أدخل بريدًا إلكترونيًا صالحًا';

  @override
  String get validationPasswordRequired => 'أدخل كلمة المرور';

  @override
  String validationPasswordShort(int min) {
    return 'استخدم $min أحرف على الأقل';
  }

  @override
  String get validationPasswordWeak =>
      'استخدم حرفًا واحدًا ورقمًا واحدًا على الأقل';

  @override
  String get validationPasswordMismatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get validationCropRequired => 'اختر المحصول';

  @override
  String get validationPhotoRequired => 'أضف صورة للورقة المصابة';

  @override
  String get validationMessageRequired => 'اكتب رسالة أولًا';

  @override
  String validationTooLong(int max) {
    return 'لا تتجاوز $max حرف';
  }

  @override
  String get authErrorInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authErrorEmailInUse =>
      'هذا البريد مستخدم في حساب آخر. سجّل الدخول بدلًا من ذلك.';

  @override
  String get authErrorWeakPassword => 'كلمة المرور ضعيفة جدًا. اختر كلمة أطول.';

  @override
  String get authErrorInvalidEmail => 'عنوان البريد الإلكتروني غير صالح.';

  @override
  String get authErrorUserDisabled => 'تم تعطيل هذا الحساب.';

  @override
  String get authErrorTooManyRequests =>
      'محاولات كثيرة جدًا. انتظر قليلًا ثم أعد المحاولة.';

  @override
  String get authErrorNetwork =>
      'لا يوجد اتصال. تحقّق من الإنترنت وأعد المحاولة.';

  @override
  String get authErrorGoogle =>
      'فشل تسجيل الدخول عبر Google. أعد المحاولة أو استخدم بريدك الإلكتروني.';

  @override
  String get authErrorNotConfigured =>
      'تسجيل الدخول غير مُعدّ في هذا الإصدار بعد (Firebase غير مُهيّأ).';

  @override
  String get authErrorFarmersOnly =>
      'هذا التطبيق مخصّص للمزارعين. يستخدم المهندسون الزراعيون والمشرفون لوحة تحكم AgriSense على الويب.';

  @override
  String get authErrorSessionExpired =>
      'انتهت جلستك. يرجى تسجيل الدخول مجددًا.';

  @override
  String get authErrorUnknown => 'فشل تسجيل الدخول. يرجى إعادة المحاولة.';

  @override
  String get errorNetwork =>
      'تعذّر الوصول إلى خادم AgriSense. تحقّق من اتصالك.';

  @override
  String get errorTimeout => 'خادم AgriSense يتأخر في الرد. أعد المحاولة.';

  @override
  String get errorServer => 'واجه خادم AgriSense مشكلة. أعد المحاولة لاحقًا.';

  @override
  String get errorPermission => 'ليست لديك صلاحية للقيام بذلك.';

  @override
  String get errorNotFound => 'تعذّر العثور على هذا العنصر.';

  @override
  String get errorTooLarge => 'هذه الصورة كبيرة جدًا للرفع.';

  @override
  String get errorThrottled =>
      'محاولات كثيرة جدًا. انتظر قليلًا ثم أعد المحاولة.';

  @override
  String get errorUnexpected => 'أرسل الخادم ردًا غير متوقع.';

  @override
  String errorGeneric(int code) {
    return 'حدث خطأ ما (الخطأ $code).';
  }

  @override
  String helloName(String name) {
    return 'مرحبًا، $name';
  }

  @override
  String get farmerFallback => 'مزارع';

  @override
  String get checkCropTitle => 'افحص محصولًا مريضًا';

  @override
  String get checkCropBody =>
      'صوّر ورقة تظهر عليها الأعراض واحصل خلال ثوانٍ على تشخيص بمساعدة الذكاء الاصطناعي، ثم يؤكده مهندس زراعي أو يصحّحه.';

  @override
  String get startReview => 'ابدأ الفحص';

  @override
  String get statSubmitted => 'المُرسلة';

  @override
  String get statAnalysing => 'قيد التحليل';

  @override
  String get statReviewed => 'المُراجعة';

  @override
  String get recentSubmissions => 'أحدث الطلبات';

  @override
  String get viewAll => 'عرض الكل';

  @override
  String get noSubmissionsTitle => 'لا توجد طلبات بعد';

  @override
  String get noSubmissionsRecent => 'سيظهر هنا أول فحص لمحصولك.';

  @override
  String get checkCropNow => 'افحص محصولًا الآن';

  @override
  String get expertHint =>
      'لديك سؤال عن حالة؟ افتحها واضغط «ناقش مع مهندس زراعي»، أو جِد كل محادثاتك في الرسائل.';

  @override
  String get statusSubmitted => 'قيد التحليل';

  @override
  String get statusDiagnosed => 'مُشخَّص';

  @override
  String get statusReviewed => 'مُراجَع';

  @override
  String get statusClosed => 'مُغلق';

  @override
  String get historyAll => 'الكل';

  @override
  String get historyEmptyMessage =>
      'أرسل صورة ورقة للحصول على تشخيص بمساعدة الذكاء الاصطناعي ونصيحة خبير.';

  @override
  String get historyFilterEmptyTitle => 'لا شيء هنا';

  @override
  String get historyFilterEmptyMessage =>
      'لا يوجد أي طلب من طلباتك بهذه الحالة بعد.';

  @override
  String cardVerified(String label) {
    return 'تحقّق منه مهندس زراعي: $label';
  }

  @override
  String cardPrediction(String label, String confidence) {
    return '$label · ثقة $confidence٪';
  }

  @override
  String get cardDelayed => 'تأخّر التحليل — يمكن لمهندس زراعي مراجعته مع ذلك';

  @override
  String get cardAnalysing => 'النموذج يحلّل صورتك…';

  @override
  String get timeJustNow => 'الآن';

  @override
  String timeMinutesAgo(int n) {
    return 'منذ $n د';
  }

  @override
  String timeHoursAgo(int n) {
    return 'منذ $n س';
  }

  @override
  String timeDaysAgo(int n) {
    return 'منذ $n ي';
  }

  @override
  String submissionTitle(int id) {
    return 'الطلب رقم $id';
  }

  @override
  String get submissionFallbackTitle => 'طلب';

  @override
  String get discussWithAgronomist => 'ناقش مع مهندس زراعي';

  @override
  String get bannerAnalysed => 'تم تحليل صورتك. سيراجع مهندس زراعي النتيجة.';

  @override
  String get bannerReceived => 'تم استلام صورتك. سيظهر التشخيص هنا بعد لحظات.';

  @override
  String submittedAt(String date) {
    return 'أُرسل في $date';
  }

  @override
  String get reportedSymptoms => 'الأعراض المُبلَّغ عنها';

  @override
  String get caseClosedTitle => 'الحالة مُغلقة';

  @override
  String get caseClosedBody =>
      'تمت أرشفة هذه الحالة. تبقى محادثتها متاحة للقراءة.';

  @override
  String get aiDiagnosis => 'تشخيص الذكاء الاصطناعي';

  @override
  String confidenceValue(String value) {
    return 'ثقة $value٪';
  }

  @override
  String get classProbabilities => 'احتمالات الأصناف';

  @override
  String get advisory => 'إرشادات';

  @override
  String modelVersion(String version) {
    return 'النموذج $version';
  }

  @override
  String get aiDisclaimer =>
      'نتيجة الذكاء الاصطناعي أداة مساعدة للقرار. يمكن لمهندس زراعي تأكيدها أو تصحيحها.';

  @override
  String get analysisDelayed => 'تأخّر التحليل';

  @override
  String get analysingPhoto => 'جارٍ تحليل صورتك…';

  @override
  String get analysisDelayedBody =>
      'لم يتمكن نموذج التشخيص من معالجة هذه الصورة بعد. يعيد الخادم المحاولة لبضع دقائق، ويمكن لمهندس زراعي إعادة التشغيل أو مراجعة الصورة مباشرة. يمكنك سؤاله عنها أدناه.';

  @override
  String get analysingBody =>
      'يقوم نموذج الذكاء الاصطناعي بتشخيص هذه الورقة على خادم AgriSense. تظهر النتيجة هنا تلقائيًا، عادةً خلال ثوانٍ.';

  @override
  String get agronomistReview => 'مراجعة المهندس الزراعي';

  @override
  String verdictConfirmed(String name, String label) {
    return 'أكّد $name التشخيص: $label.';
  }

  @override
  String verdictCorrected(String name, String label) {
    return 'صحّح $name التشخيص إلى $label.';
  }

  @override
  String get anAgronomist => 'مهندس زراعي';

  @override
  String get removePhoto => 'إزالة الصورة';

  @override
  String get addLeafPhoto => 'أضف صورة ورقة';

  @override
  String get takePhoto => 'التقط صورة';

  @override
  String get takePhotoSubtitle => 'استخدم كاميرا الهاتف';

  @override
  String get chooseGallery => 'اختر من المعرض';

  @override
  String get chooseGallerySubtitle => 'اختر صورة موجودة';

  @override
  String get changePhoto => 'تغيير الصورة';

  @override
  String get photoHint => 'التقط صورة قريبة وواضحة للورقة المصابة';

  @override
  String get cropDetails => 'تفاصيل المحصول';

  @override
  String get cropLabel => 'المحصول';

  @override
  String get regionLabel => 'المنطقة (اختياري)';

  @override
  String get regionHint => 'اختر منطقتك';

  @override
  String get noRegions => 'لا توجد مناطق مُعدّة بعد';

  @override
  String get selectCrop => 'اختر المحصول';

  @override
  String get symptomsLabel => 'الأعراض (اختياري)';

  @override
  String get symptomsHint =>
      'مثال: بقع صفراء على الأوراق السفلية تنتشر منذ 5 أيام';

  @override
  String get aiNotice =>
      'نتائج الذكاء الاصطناعي أداة مساعدة للقرار وليست تشخيصًا نهائيًا. يمكن لمهندس زراعي مراجعة الحالة وتأكيد النتيجة.';

  @override
  String get submitForDiagnosis => 'إرسال للتشخيص';

  @override
  String get privacyNote =>
      'تُحفظ صورتك بشكل خاص على خادم AgriSense. لا يراها إلا أنت والمهندسون الزراعيون.';

  @override
  String get uploading => 'جارٍ رفع صورة الورقة…';

  @override
  String get imageUnreadable => 'تعذّرت قراءة الصورة المختارة. جرّب صورة أخرى.';

  @override
  String get imageTooLarge => 'هذه الصورة أكبر من 5 ميغابايت. اختر صورة أصغر.';

  @override
  String get pickerFailed =>
      'تعذّر فتح الكاميرا أو المعرض. تحقّق من أذونات التطبيق.';

  @override
  String get requestSent =>
      'تم إرسال الطلب. سنُعلمك عندما يصبح التشخيص جاهزًا.';

  @override
  String get conversationsIntro =>
      'محادثاتك مع المهندسين الزراعيين، الأحدث أولًا.';

  @override
  String get conversationsEmptyTitle => 'لا توجد محادثات بعد';

  @override
  String get conversationsEmptyMessage =>
      'لكل فحص ترسله محادثة خاصة به مع المهندسين الزراعيين الذين يراجعونه.';

  @override
  String get noMessagesYet => 'لا توجد رسائل بعد. اضغط لسؤال مهندس زراعي.';

  @override
  String youPrefix(String body) {
    return 'أنت: $body';
  }

  @override
  String messageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رسالة',
      many: '$count رسالة',
      few: '$count رسائل',
      two: 'رسالتان',
      one: 'رسالة واحدة',
      zero: 'لا رسائل',
    );
    return '$_temp0';
  }

  @override
  String get chatTitle => 'محادثة الحالة';

  @override
  String get chatEmptyTitle => 'اسأل مهندسًا زراعيًا';

  @override
  String get chatEmptyBody =>
      'يرى المهندسون الزراعيون الذين يراجعون هذه الحالة رسائلك على لوحة التحكم ويردّون هنا، عادةً خلال يوم عمل.';

  @override
  String get chatSuggestion1 => 'هل التشخيص مؤكّد؟';

  @override
  String get chatSuggestion2 => 'كيف يجب أن أعالج هذا؟';

  @override
  String get chatSuggestion3 => 'هل يجب أن أزيل الأوراق المصابة؟';

  @override
  String get chatClosed => 'هذه الحالة مُغلقة، لذا المحادثة للقراءة فقط.';

  @override
  String get chatHint => 'اكتب رسالة…';

  @override
  String get sendMessage => 'إرسال الرسالة';

  @override
  String get you => 'أنت';

  @override
  String get agronomist => 'مهندس زراعي';

  @override
  String get chatLoadFailed => 'تعذّر تحميل المحادثة.';

  @override
  String get newMessagesArrived => 'ردّ جديد من المهندس الزراعي';

  @override
  String get notSignedIn => 'غير مسجّل الدخول';

  @override
  String get farmerAccount => 'حساب مزارع';

  @override
  String get accountDetails => 'تفاصيل الحساب';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get appAndConnection => 'التطبيق والاتصال';

  @override
  String get server => 'الخادم';

  @override
  String get version => 'الإصدار';

  @override
  String get profileFootnote =>
      'AgriSense — مشروع تخرّج. تشخيصات الذكاء الاصطناعي أداة مساعدة للقرار ولا تغني عن تقييم المهندس الزراعي.';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get appearance => 'المظهر';

  @override
  String get themeSystem => 'النظام';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get language => 'اللغة';

  @override
  String get languageSystem => 'لغة الجهاز';

  @override
  String get notificationsTitle => 'الإشعارات';

  @override
  String get notificationsOn =>
      'الإشعارات مفعّلة: تصلك التشخيصات والمراجعات والردود.';

  @override
  String get notificationsOff =>
      'الإشعارات متوقفة. اسمح بها لتطبيق AgriSense في إعدادات الهاتف.';

  @override
  String get notificationsUnavailable =>
      'الإشعارات غير مُعدّة في هذا الإصدار بعد.';

  @override
  String get notificationChannelName => 'تحديثات الحالات';

  @override
  String get notificationChannelDescription =>
      'التشخيصات ومراجعات المهندسين الزراعيين والردود حول محاصيلك.';
}
