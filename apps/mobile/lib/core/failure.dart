enum FailureCode {
  invalidInput,
  unavailable,
  denied,
  conflict,
  rateLimited,
  reauthRequired,
}

class AppFailure implements Exception {
  const AppFailure(this.code);
  final FailureCode code;
  @override
  String toString() => 'AppFailure(${code.name})';
}

String failureMessage(Object error) => switch (error) {
  AppFailure(code: FailureCode.invalidInput) =>
    'راجع البيانات المدخلة وحاول مجددًا.',
  AppFailure(code: FailureCode.denied) =>
    'تعذر إتمام الطلب. تحقق من الجلسة وصلاحية الوصول.',
  AppFailure(code: FailureCode.conflict) =>
    'تغيرت البيانات. حدّث القائمة ثم أعد المحاولة.',
  AppFailure(code: FailureCode.rateLimited) =>
    'طلبات كثيرة. انتظر قليلًا قبل المحاولة مجددًا.',
  AppFailure(code: FailureCode.reauthRequired) => 'يلزم تأكيد هويتك برمز جديد.',
  _ => 'تعذر الاتصال بالخدمة. بيانات النموذج محفوظة هنا؛ حاول مجددًا.',
};
