/// Reading an English invoice on the phone: what was seen, and two suggestions
/// the user must confirm (docs/DISCOVERY.md, phase 8: a candidate is untrusted
/// until confirmed). Every suggestion carries the line it was read from.
library;

/// One line of recognised text and, once translated, its Arabic rendering.
class ReadLine {
  const ReadLine(this.original, [this.arabic]);
  final String original;

  /// Machine translation for casual reading; never used as data.
  final String? arabic;
}

class AmountCandidate {
  const AmountCandidate({
    required this.amount,
    required this.sourceLine,
    this.currency,
  });

  /// Exact decimal text with at most two decimals, never a double.
  final String amount;

  /// ISO code when the invoice showed one, else null.
  final String? currency;
  final String sourceLine;
}

class DateCandidate {
  const DateCandidate({required this.date, required this.sourceLine});
  final DateTime date;
  final String sourceLine;
}

class InvoiceSuggestions {
  const InvoiceSuggestions({this.amount, this.date, this.ambiguousDateLine});

  final AmountCandidate? amount;
  final DateCandidate? date;

  /// A date such as 03/04/2026 that could be either day-first or month-first.
  /// Not guessed: the user picks the date.
  final String? ambiguousDateLine;
}

abstract final class InvoiceParser {
  static const _totalKeywords = [
    'grand total',
    'total due',
    'amount due',
    'balance due',
    'total amount',
    'amount payable',
    'net total',
    'total',
  ];

  static const _currencies = {
    'SAR': 'SAR',
    'SR': 'SAR',
    'USD': 'USD',
    r'$': 'USD',
    'EUR': 'EUR',
    '€': 'EUR',
    'GBP': 'GBP',
    '£': 'GBP',
    'AED': 'AED',
  };

  static final _money = RegExp(
    r'(SAR|SR|USD|EUR|GBP|AED|\$|€|£)?\s*'
    r'(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d+))?'
    r'(?![\d,.]*\d)\s*(SAR|SR|USD|EUR|GBP|AED)?',
    caseSensitive: false,
  );

  static const _months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'sept': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  static final _isoDate = RegExp(r'\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b');
  static final _numericDate = RegExp(
    r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})\b',
  );
  static final _dayMonthName = RegExp(
    r'\b(\d{1,2})[\s-]+([A-Za-z]{3,9})\.?[\s,-]+(\d{4})\b',
  );
  static final _monthNameDay = RegExp(
    r'\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b',
  );

  static InvoiceSuggestions parse(List<String> lines, {DateTime? today}) {
    final now = today ?? DateTime.now();
    final date = _date(lines, now);
    return InvoiceSuggestions(
      amount: _amount(lines),
      date: date.$1,
      ambiguousDateLine: date.$1 == null ? date.$2 : null,
    );
  }

  static AmountCandidate? _amount(List<String> lines) {
    for (final keyword in _totalKeywords) {
      for (var i = 0; i < lines.length; i++) {
        final lower = lines[i].toLowerCase();
        if (!lower.contains(keyword)) continue;
        if (keyword == 'total' && lower.contains('subtotal')) continue;
        if (keyword == 'total' && lower.contains('sub total')) continue;
        // A total label is often on its own line with the figure below it.
        final candidate =
            _lastAmountOn(lines[i]) ??
            (i + 1 < lines.length ? _lastAmountOn(lines[i + 1]) : null);
        if (candidate != null) return candidate;
      }
    }
    return null;
  }

  static AmountCandidate? _lastAmountOn(String line) {
    // European grouping (1.234,50) is refused rather than misread by 100x.
    if (RegExp(r'\d\.\d{3},\d').hasMatch(line)) return null;
    AmountCandidate? last;
    for (final match in _money.allMatches(line)) {
      final whole = match.group(2)!.replaceAll(',', '');
      final fraction = match.group(3);
      if (fraction != null && fraction.length > 2) continue;
      final amount = fraction == null ? whole : '$whole.$fraction';
      if (!RegExp(r'^[0-9]{1,15}(\.[0-9]{1,2})?$').hasMatch(amount)) continue;
      final symbol = (match.group(1) ?? match.group(4))?.toUpperCase();
      last = AmountCandidate(
        amount: amount,
        currency: symbol == null ? null : _currencies[symbol],
        sourceLine: line,
      );
    }
    return last;
  }

  /// Returns (date, ambiguous line). Lines naming a date come first.
  static (DateCandidate?, String?) _date(List<String> lines, DateTime now) {
    final ordered = [
      ...lines.where((l) => l.toLowerCase().contains('date')),
      ...lines.where((l) => !l.toLowerCase().contains('date')),
    ];
    String? ambiguous;
    for (final line in ordered) {
      final result = _dateOn(line, now);
      if (result == _ambiguous) {
        ambiguous ??= line;
        continue;
      }
      if (result != null) {
        return (DateCandidate(date: result, sourceLine: line), null);
      }
    }
    return (null, ambiguous);
  }

  static final _ambiguous = DateTime.utc(0);

  static DateTime? _dateOn(String line, DateTime now) {
    final iso = _isoDate.firstMatch(line);
    if (iso != null) {
      return _valid(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
        now,
      );
    }
    final named = _dayMonthName.firstMatch(line);
    if (named != null) {
      final month = _months[named.group(2)!.toLowerCase().substring(0, 3)];
      if (month != null) {
        return _valid(
          int.parse(named.group(3)!),
          month,
          int.parse(named.group(1)!),
          now,
        );
      }
    }
    final monthFirst = _monthNameDay.firstMatch(line);
    if (monthFirst != null) {
      final month = _months[monthFirst.group(1)!.toLowerCase().substring(0, 3)];
      if (month != null) {
        return _valid(
          int.parse(monthFirst.group(3)!),
          month,
          int.parse(monthFirst.group(2)!),
          now,
        );
      }
    }
    final numeric = _numericDate.firstMatch(line);
    if (numeric != null) {
      final a = int.parse(numeric.group(1)!);
      final b = int.parse(numeric.group(2)!);
      final year = int.parse(numeric.group(3)!);
      if (a > 12 && b <= 12) return _valid(year, b, a, now);
      if (b > 12 && a <= 12) return _valid(year, a, b, now);
      if (a == b) return _valid(year, a, b, now);
      return _ambiguous;
    }
    return null;
  }

  /// A real calendar day, not in the future (money cannot be spent ahead).
  static DateTime? _valid(int year, int month, int day, DateTime now) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    final today = DateTime(now.year, now.month, now.day);
    if (date.isAfter(today) || year < today.year - 20) return null;
    return date;
  }
}
