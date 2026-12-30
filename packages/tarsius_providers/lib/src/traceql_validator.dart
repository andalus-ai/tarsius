import 'dart:async';

import 'package:tarsius_core/tarsius_core.dart';

/// Local TraceQL parser supplied by an integration package.
///
/// Implementations must parse syntax only. They must not query Tempo or
/// execute the expression against stored traces.
typedef TraceQLValidator =
    FutureOr<QueryValidationResult> Function(String expression);
