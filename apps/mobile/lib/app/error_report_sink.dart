import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/error_reporter.dart';

/// Sends reports only for a signed-in session; otherwise they wait.
ErrorReportSend supabaseErrorReportSend(SupabaseClient client) =>
    (reports) async {
      if (client.auth.currentSession == null) {
        throw StateError('signed_out');
      }
      await client
          .rpc('report_client_errors', params: {'p_reports': reports})
          .timeout(const Duration(seconds: 15));
    };
