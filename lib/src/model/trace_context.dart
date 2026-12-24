import 'package:en_logger/en_logger.dart';

/// {@template en_logger_trace_context}
/// # EnLoggerTraceContext
/// ## Description
/// The trace that was active when a log was created: it links the log to the
/// operation, possibly distributed across several services, it belongs to.
///
/// [EnLogger] reads it from its `traceContextProvider`.
///
/// The ids follow the W3C Trace Context format, also used by OpenTelemetry.
/// The format is not checked: tracing SDKs already provide valid ids.
///
/// ## Example:
/// ```dart
/// const EnLoggerTraceContext(
///   traceId: '4bf92f3577b34da6a3ce929d0e0e4736',
///   spanId: '00f067aa0ba902b7',
///   traceFlags: 1,
/// );
/// ```
/// {@endtemplate}
final class EnLoggerTraceContext {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerTraceContext] instance.
  ///
  /// ## Parameters
  /// [traceId] - The id of the trace: 32 lowercase hexadecimal digits,
  /// not all zeros.
  ///
  /// [spanId] - Optional id of the active span: 16 lowercase hexadecimal
  /// digits, not all zeros.
  ///
  /// [traceFlags] - Optional flags of the trace, between 0 and 255.
  ///
  /// {@macro en_logger_trace_context}
  const EnLoggerTraceContext({
    required this.traceId,
    this.spanId,
    this.traceFlags,
  }) : assert(
          traceFlags == null || (traceFlags >= 0 && traceFlags <= 255),
          'traceFlags must be between 0 and 255',
        );

  /// The id of the trace, shared by all its spans: 32 lowercase hexadecimal
  /// digits, not all zeros.
  final String traceId;

  /// The id of the active span, a single operation of the trace: 16 lowercase
  /// hexadecimal digits, not all zeros. `null` if not available.
  final String? spanId;

  /// The flags of the trace: 8 bits, so a value between 0 and 255.
  /// `null` if not available.
  ///
  /// The least significant bit means "sampled": when it is set (e.g. `1`),
  /// the trace may have been recorded.
  final int? traceFlags;
}
