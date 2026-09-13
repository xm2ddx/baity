import 'package:flutter/material.dart';

import '../../../l10n/app_text.dart';
import '../../../app/about_app_page.dart';
import 'auth_controller.dart';

/// Email code sign-in. No password is collected, so there is no password to
/// leak, and the code field never reaches a log or an autofill save prompt.
class SignInPage extends StatefulWidget {
  const SignInPage({required this.controller, super.key});

  final AuthController controller;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _email = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        IconButton(
          key: const Key('sign-in-about'),
          tooltip: AppText.aboutApp,
          icon: const Icon(Icons.info_outline),
          onPressed: () => Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => const AboutAppPage())),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final controller = widget.controller;
              final awaitingCode = controller.codeEmail != null;
              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(28),
                children: [
                  const Icon(
                    Icons.home_outlined,
                    size: 64,
                    semanticLabel: AppText.appName,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppText.appName,
                    style: Theme.of(context).textTheme.displaySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(AppText.tagline, textAlign: TextAlign.center),
                  const SizedBox(height: 40),
                  Text(
                    awaitingCode
                        ? AppText.signInConfirmTitle
                        : AppText.signInTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(AppText.signInIntro),
                  const SizedBox(height: 24),
                  TextField(
                    key: const Key('sign-in-email-field'),
                    controller: _email,
                    enabled: !controller.busy && !awaitingCode,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: AppText.email,
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  if (awaitingCode) ...[
                    const SizedBox(height: 16),
                    const Text(AppText.codeSent),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('sign-in-code-field'),
                      controller: _code,
                      enabled: !controller.busy,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      decoration: const InputDecoration(
                        labelText: AppText.verificationCode,
                      ),
                    ),
                  ],
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(controller.error!),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('sign-in-submit'),
                    onPressed: controller.busy
                        ? null
                        : () => awaitingCode
                              ? controller.verify(_code.text)
                              : controller.sendCode(_email.text),
                    child: Text(
                      controller.busy
                          ? AppText.verifying
                          : awaitingCode
                          ? AppText.confirmAndEnter
                          : AppText.sendCode,
                    ),
                  ),
                  if (awaitingCode)
                    TextButton(
                      onPressed: controller.busy
                          ? null
                          : () => controller.sendCode(controller.codeEmail!),
                      child: const Text(AppText.resendCode),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
