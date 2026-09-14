import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/expense_text.dart';
import '../../../l10n/invoice_text.dart';
import '../../invoices/domain/invoice_ports.dart';
import '../../invoices/domain/invoice_reading.dart';
import '../../invoices/presentation/invoice_reading_page.dart';
import '../domain/expense.dart';
import 'expense_controller.dart';
import 'expense_donut.dart';
import 'expense_labels.dart';

/// The household ledger. Totals are shown per currency and a refund keeps its
/// own line, so the screen never reports one merged figure that hides either.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({
    required this.scope,
    this.assetId,
    this.assetName,
    this.embedded = false,
    super.key,
  });

  final HomeScope scope;
  final String? assetId;
  final String? assetName;

  /// Shown as a tab of the home: no back arrow, which would close the home.
  final bool embedded;

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  late final ExpenseController _controller = ExpenseController(
    repository: widget.scope.expenses,
    home: widget.scope.home,
    assetId: widget.assetId,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final draft = await showDialog<_ExpenseDraft>(
      context: context,
      builder: (context) =>
          _ExpenseDialog(invoices: widget.scope.invoiceReading),
    );
    if (draft == null) return;
    await _controller.save(
      amount: draft.amount,
      currency: draft.currency,
      occurredOn: draft.occurredOn,
      kind: draft.kind,
      notes: draft.notes,
    );
  }

  Future<void> _delete(Expense expense) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(ExpenseText.remove),
            content: const Text(ExpenseText.removeWarning),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(AppText.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(AppText.confirm),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;
    await _controller.delete(expense);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: !widget.embedded,
      title: Text(
        widget.assetId == null ? ExpenseText.title : ExpenseText.assetExpenses,
      ),
    ),
    floatingActionButton: _controller.canRecord
        ? FloatingActionButton.extended(
            key: const Key('expense-add'),
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text(ExpenseText.add),
          )
        : null,
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return ListView(
          padding: pagePadding(context, bottom: 96),
          children: [
            // The household ledger gets the intro; one appliance's list is
            // opened from that appliance and already says whose it is.
            if (widget.assetId == null)
              const SectionIntro(
                title: ExpenseText.title,
                description: ExpenseText.overviewIntro,
                icon: Icons.receipt_long_outlined,
              ),
            if (widget.assetName != null) ...[
              Card(child: ListTile(title: Text(widget.assetName!))),
              const SizedBox(height: 16),
            ],
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (_controller.totals.isNotEmpty) ...[
              SpendingDonut(totals: _controller.totals),
              const SizedBox(height: 16),
              Text(
                ExpenseText.totals,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (final total in _controller.totals)
                      ListTile(
                        title: Text(total.money.display),
                        subtitle: Text(
                          '${expenseKindLabel(total.kind)} · ${ExpenseText.entries(total.entries)}',
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(ExpenseText.totalsPerCurrency),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(ExpenseText.refundSeparate),
              const SizedBox(height: 24),
            ],
            if (_controller.loaded && _controller.expenses.isEmpty)
              const AppEmptyState(
                icon: Icons.receipt_long_outlined,
                title: ExpenseText.emptyTitle,
                body: ExpenseText.emptyBody,
              )
            else
              for (final expense in _controller.expenses)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(expense.money.display),
                      subtitle: Text(
                        [
                          expenseKindLabel(expense.kind),
                          expenseDate(expense.occurredOn),
                          if (expense.maintenanceEventId != null)
                            ExpenseText.linkedToMaintenance,
                          if ((expense.notes ?? '').isNotEmpty) expense.notes!,
                        ].join(' · '),
                      ),
                      trailing: _controller.canDelete
                          ? IconButton(
                              tooltip: ExpenseText.remove,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(expense),
                            )
                          : null,
                    ),
                  ),
                ),
          ],
        );
      },
    ),
  );
}

class _ExpenseDraft {
  const _ExpenseDraft({
    required this.amount,
    required this.currency,
    required this.occurredOn,
    required this.kind,
    this.notes,
  });

  final String amount;
  final String currency;
  final DateTime occurredOn;
  final ExpenseKind kind;
  final String? notes;
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({this.invoices});

  /// Null when this build cannot read invoices; the button is then absent.
  final InvoiceReadingServices? invoices;

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  static final _amountPattern = RegExp(r'^[0-9]{1,15}(\.[0-9]{1,2})?$');

  final _amount = TextEditingController();
  final _notes = TextEditingController();
  ExpenseKind _kind = ExpenseKind.maintenance;
  DateTime _occurredOn = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _amountValid => _amountPattern.hasMatch(_amount.text.trim());

  /// Suggestions only fill the form; the user still reviews and saves it.
  Future<void> _readInvoice() async {
    final result = await Navigator.of(context).push<InvoiceSuggestions>(
      MaterialPageRoute(
        builder: (_) => InvoiceReadingPage(services: widget.invoices!),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final amount = result.amount;
      if (amount != null) _amount.text = amount.amount;
      final date = result.date;
      if (date != null) _occurredOn = date.date;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredOn,
      firstDate: DateTime(now.year - 20),
      // Money cannot have been spent in the future.
      lastDate: now,
    );
    if (picked != null) setState(() => _occurredOn = picked);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(ExpenseText.add),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.invoices != null) ...[
            OutlinedButton.icon(
              key: const Key('expense-read-invoice'),
              onPressed: _readInvoice,
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text(InvoiceText.readInvoice),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('expense-amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: ExpenseText.amount,
              hintText: ExpenseText.amountHint,
              suffixText: 'SAR',
              errorText: _amount.text.trim().isEmpty || _amountValid
                  ? null
                  : ExpenseText.amountInvalid,
            ),
          ),
          const SizedBox(height: 12),
          const Text(ExpenseText.kind),
          const SizedBox(height: 8),
          DropdownButtonFormField<ExpenseKind>(
            key: const Key('expense-kind'),
            initialValue: _kind,
            isExpanded: true,
            items: [
              for (final kind in ExpenseKind.values)
                if (kind != ExpenseKind.unknown)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(expenseKindLabel(kind)),
                  ),
            ],
            onChanged: (value) => setState(() => _kind = value ?? _kind),
          ),
          if (_kind.isRefund)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(ExpenseText.refundSeparate),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${ExpenseText.occurredOn}: ${expenseDate(_occurredOn)}',
                ),
              ),
              TextButton(
                onPressed: _pickDate,
                child: const Text(AppText.pickDate),
              ),
            ],
          ),
          TextField(
            key: const Key('expense-notes'),
            controller: _notes,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: ExpenseText.notes),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('expense-submit'),
        onPressed: _amountValid
            ? () => Navigator.of(context).pop(
                _ExpenseDraft(
                  amount: _amount.text.trim(),
                  currency: 'SAR',
                  occurredOn: _occurredOn,
                  kind: _kind,
                  notes: _notes.text,
                ),
              )
            : null,
        child: const Text(AppText.save),
      ),
    ],
  );
}
