import 'package:flutter/material.dart';

import '../../../app/widgets/app_states.dart';
import '../../../core/failure.dart';
import '../../../l10n/app_text.dart';
import '../domain/home_repository.dart';

/// Joining is a paste-the-token flow on purpose: no invitation deep link is
/// published, so there is no link to replay or guess (§37).
class JoinHomePage extends StatefulWidget {
  const JoinHomePage({required this.repository, super.key});

  final HomeRepository repository;

  @override
  State<JoinHomePage> createState() => _JoinHomePageState();
}

class _JoinHomePageState extends State<JoinHomePage> {
  static final _tokenPattern = RegExp(r'^[0-9a-f]{64}$');

  final _token = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = _token.text.trim().toLowerCase();
      if (!_tokenPattern.hasMatch(token)) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      await widget.repository.acceptInvitation(token);
      if (mounted) Navigator.of(context).pop(true);
    } catch (failure) {
      if (mounted) setState(() => _error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppText.joinHome)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          key: const Key('join-token-field'),
          controller: _token,
          enabled: !_busy,
          autofocus: true,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 64,
          decoration: const InputDecoration(labelText: AppText.inviteToken),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          AppMessage(text: _error!),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('join-submit'),
          onPressed: _busy ? null : _join,
          child: Text(_busy ? AppText.verifying : AppText.join),
        ),
      ],
    ),
  );
}
