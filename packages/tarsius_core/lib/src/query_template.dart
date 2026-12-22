import 'scope.dart';

/// Replaces `{{organization}}`, `{{application}}` and `{{environment}}` so one
/// dashboard definition works for every scope.
String renderQuery(String expression, TarsiusScope scope) => expression
    .replaceAll('{{organization}}', scope.organizationId)
    .replaceAll('{{application}}', scope.applicationId)
    .replaceAll('{{environment}}', scope.environmentId);
