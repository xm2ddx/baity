import 'package:flutter/material.dart';

import '../l10n/app_text.dart';
import '../l10n/ledger_text.dart';

/// Public, local information: accessible before sign-in and without a backend.
class AboutAppPage extends StatelessWidget {
  const AboutAppPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppText.aboutApp)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          AppText.appName,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(AppText.tagline),
        const SizedBox(height: 24),
        const Text(AppText.licensesIntro),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            key: const Key('app-package-licenses'),
            leading: const Icon(Icons.description_outlined),
            title: const Text(AppText.packageLicenses),
            subtitle: const Text(AppText.packageLicensesHint),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const LicensePage(applicationName: AppText.appName),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('app-almarai-license'),
            leading: const Icon(Icons.font_download_outlined),
            title: const Text(LedgerText.almaraiLicense),
            subtitle: const Text(LedgerText.almaraiLicenseHint),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const FontLicensePage(
                  title: LedgerText.almaraiLicense,
                  asset: 'assets/fonts/almarai/OFL.txt',
                  textKey: Key('almarai-license-text'),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('app-amiri-license'),
            leading: const Icon(Icons.font_download_outlined),
            title: const Text(AppText.amiriLicense),
            subtitle: const Text(AppText.amiriLicenseHint),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AmiriLicensePage()),
            ),
          ),
        ),
      ],
    ),
  );
}

class AmiriLicensePage extends StatelessWidget {
  const AmiriLicensePage({super.key});

  @override
  Widget build(BuildContext context) => const FontLicensePage(
    title: AppText.amiriLicense,
    asset: 'assets/fonts/amiri/OFL.txt',
    textKey: Key('amiri-license-text'),
  );
}

/// A bundled font licence, shown verbatim.
class FontLicensePage extends StatefulWidget {
  const FontLicensePage({
    required this.title,
    required this.asset,
    required this.textKey,
    super.key,
  });

  final String title;
  final String asset;
  final Key textKey;

  @override
  State<FontLicensePage> createState() => _FontLicensePageState();
}

class _FontLicensePageState extends State<FontLicensePage> {
  Future<String>? _license;

  Future<String> _read() =>
      DefaultAssetBundle.of(context).loadString(widget.asset, cache: false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _license = _read();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder<String>(
      future: _license,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError ||
            snapshot.data == null ||
            snapshot.data!.trim().isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    AppText.licenseUnavailable,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _license = _read();
                    }),
                    child: const Text(AppText.retry),
                  ),
                ],
              ),
            ),
          );
        }
        // Preserve the bundled license verbatim, including attribution. Its
        // English paragraphs remain LTR inside the Arabic navigation shell.
        return Scrollbar(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                snapshot.data!,
                key: widget.textKey,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
              ),
            ),
          ),
        );
      },
    ),
  );
}
