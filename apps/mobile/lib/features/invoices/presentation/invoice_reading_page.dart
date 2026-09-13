import 'package:flutter/material.dart';

import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/invoice_text.dart';
import '../domain/invoice_ports.dart';
import '../domain/invoice_reading.dart';
import 'invoice_reading_controller.dart';

/// Reads an English invoice photo and returns the suggestions the user chose to
/// use. Nothing is returned unless the user presses the button, and an amount
/// in another currency is shown but never carried into a riyal expense.
class InvoiceReadingPage extends StatefulWidget {
  const InvoiceReadingPage({required this.services, super.key});

  final InvoiceReadingServices services;

  @override
  State<InvoiceReadingPage> createState() => _InvoiceReadingPageState();
}

class _InvoiceReadingPageState extends State<InvoiceReadingPage> {
  late final _controller = InvoiceReadingController(widget.services);

  @override
  void initState() {
    super.initState();
    _controller.checkTranslation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static AmountCandidate? _usableAmount(InvoiceSuggestions? suggestions) {
    final amount = suggestions?.amount;
    if (amount == null) return null;
    return amount.currency == null || amount.currency == 'SAR' ? amount : null;
  }

  Widget _suggestion({
    required String label,
    required String? value,
    required String? source,
    String? note,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        if (value == null)
          const Text(InvoiceText.notFound)
        else
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        if (source != null)
          Text(
            InvoiceText.readFrom(source),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (note != null) Text(note),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(InvoiceText.title)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final suggestions = _controller.suggestions;
        final amount = suggestions?.amount;
        final usable = _usableAmount(suggestions);
        final date = suggestions?.date;
        final localizations = MaterialLocalizations.of(context);
        return ListView(
          padding: pagePadding(context),
          children: [
            const SectionIntro(
              title: InvoiceText.title,
              description: InvoiceText.intro,
              icon: Icons.document_scanner_outlined,
            ),
            const Text(InvoiceText.limits),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('invoice-camera'),
                  onPressed: _controller.busy
                      ? null
                      : () => _controller.readPhoto(camera: true),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text(InvoiceText.camera),
                ),
                OutlinedButton.icon(
                  key: const Key('invoice-gallery'),
                  onPressed: _controller.busy
                      ? null
                      : () => _controller.readPhoto(camera: false),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text(InvoiceText.gallery),
                ),
              ],
            ),
            if (_controller.busy) const LinearProgressIndicator(),
            if (_controller.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_controller.error!),
              ),
            if (_controller.read && _controller.lines.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(InvoiceText.nothingRead),
              ),
            if (_controller.lines.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                key: const Key('invoice-suggestions'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        InvoiceText.suggestions,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      _suggestion(
                        label: InvoiceText.amount,
                        value: amount == null
                            ? null
                            : '${amount.amount} ${amount.currency ?? ''}'
                                  .trim(),
                        source: amount?.sourceLine,
                        note: amount != null && usable == null
                            ? InvoiceText.otherCurrency(amount.currency!)
                            : null,
                      ),
                      _suggestion(
                        label: InvoiceText.date,
                        value: date == null
                            ? null
                            : localizations.formatMediumDate(date.date),
                        source: date?.sourceLine,
                        note: suggestions?.ambiguousDateLine == null
                            ? null
                            : InvoiceText.ambiguousDate,
                      ),
                      FilledButton(
                        key: const Key('invoice-use'),
                        onPressed: usable == null && date == null
                            ? null
                            : () => Navigator.of(context).pop(
                                InvoiceSuggestions(amount: usable, date: date),
                              ),
                        child: const Text(InvoiceText.useSuggestions),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!_controller.translationReady)
                Card(
                  key: const Key('invoice-translation-offer'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(InvoiceText.translationOffer),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('invoice-download-translation'),
                          onPressed: _controller.busy
                              ? null
                              : _controller.enableTranslation,
                          child: const Text(InvoiceText.downloadTranslation),
                        ),
                        if (_controller.translationUnavailable)
                          const Text(InvoiceText.translationNeedsWifi),
                      ],
                    ),
                  ),
                ),
              Text(
                InvoiceText.text,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (_controller.translationReady)
                const Text(InvoiceText.translationHint),
              const SizedBox(height: 8),
              for (final (index, line) in _controller.lines.indexed)
                Card(
                  key: Key('invoice-line-$index'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          line.original,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          semanticsLabel:
                              '${InvoiceText.original}: ${line.original}',
                        ),
                        if (line.arabic != null) ...[
                          const Divider(),
                          Text(
                            line.arabic!,
                            semanticsLabel:
                                '${InvoiceText.arabic}: ${line.arabic}',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
