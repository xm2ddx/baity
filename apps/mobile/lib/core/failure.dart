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

/// What the user reads when something fails. Each message says what to do next
/// and promises nothing the screen does not do: an unknown failure never claims
/// that entered data was kept, because not every screen has a form.
String failureMessage(Object error) => switch (error) {
  AppFailure(code: FailureCode.invalidInput) =>
    'راجع البيانات المدخلة وحاول مجددًا.',
  AppFailure(code: FailureCode.denied) => 'لا تملك صلاحية لهذا الإجراء، أو انتهت جلستك. سجّل الدخول من جديد إن تكرر ذلك.',
  AppFailure(code: FailureCode.conflict) =>
    'تغيرت البيانات. حدّث القائمة ثم أعد المحاولة.',
  AppFailure(code: FailureCode.rateLimited) =>
    'طلبات كثيرة. انتظر قليلًا قبل المحاولة مجددًا.',
  AppFailure(code: FailureCode.reauthRequired) => 'يلزم تأكيد هويتك برمز جديد.',
  _ => 'تعذر الاتصال بالخدمة. تحقق من الإنترنت ثم حاول مجددًا.',
};
