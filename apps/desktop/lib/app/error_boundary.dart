import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../design_system/tokens/app_colors.dart';
import '../l10n/app_localizations.dart';

/// Captures subtree errors via [captureError] or global Flutter error hooks
/// and renders [AppErrorRecoveryView] with copyable diagnostics and Home reset.
class AppErrorBoundary extends StatefulWidget {
  const AppErrorBoundary({
    required this.child,
    this.onBackToHome,
    this.initialError,
    this.initialStackTrace,
    super.key,
  });

  final Widget child;
  final VoidCallback? onBackToHome;
  final Object? initialError;
  final StackTrace? initialStackTrace;

  static final AppLogger _logger = AppLogger('ErrorBoundary');
  static VoidCallback? _registeredBackToHome;

  /// Installs global [FlutterError.onError], [PlatformDispatcher.instance.onError],
  /// and [ErrorWidget.builder] hooks logging via [AppLogger] and rendering
  /// [AppErrorRecoveryView] when widget build errors occur.
  static void installGlobalHooks({
    VoidCallback? onBackToHome,
    void Function(FlutterErrorDetails details)? onFlutterError,
    bool Function(Object error, StackTrace stackTrace)? onPlatformError,
  }) {
    if (onBackToHome != null) {
      _registeredBackToHome = onBackToHome;
    }

    FlutterError.onError = (FlutterErrorDetails details) {
      _logger.severe(
        'Unhandled Flutter error',
        details.exception,
        details.stack,
      );
      if (onFlutterError != null) {
        onFlutterError(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
      _logger.severe('Unhandled platform/async error', error, stackTrace);
      if (onPlatformError != null) {
        return onPlatformError(error, stackTrace);
      }
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      return AppErrorRecoveryView(
        error: details.exception,
        stackTrace: details.stack,
        onBackToHome: onBackToHome ?? _registeredBackToHome,
      );
    };
  }

  /// Finds the nearest [AppErrorBoundaryState] in the widget tree, if any.
  static AppErrorBoundaryState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<AppErrorBoundaryState>();
  }

  @override
  State<AppErrorBoundary> createState() => AppErrorBoundaryState();
}

/// State backing [AppErrorBoundary], allowing manual error reporting and reset.
class AppErrorBoundaryState extends State<AppErrorBoundary> {
  Object? _capturedError;
  StackTrace? _capturedStackTrace;
  VoidCallback? _ownedGlobalCallback;

  @override
  void initState() {
    super.initState();
    _capturedError = widget.initialError;
    _capturedStackTrace = widget.initialStackTrace;
    _registerCallback();
  }

  @override
  void didUpdateWidget(covariant AppErrorBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialError != widget.initialError ||
        oldWidget.initialStackTrace != widget.initialStackTrace) {
      _capturedError = widget.initialError;
      _capturedStackTrace = widget.initialStackTrace;
    }
    if (oldWidget.onBackToHome != widget.onBackToHome) {
      _unregisterCallback();
      _registerCallback();
    }
  }

  @override
  void dispose() {
    _unregisterCallback();
    super.dispose();
  }

  void _registerCallback() {
    if (widget.onBackToHome != null) {
      _ownedGlobalCallback = widget.onBackToHome;
      AppErrorBoundary._registeredBackToHome = _ownedGlobalCallback;
    }
  }

  void _unregisterCallback() {
    if (_ownedGlobalCallback != null &&
        identical(
          AppErrorBoundary._registeredBackToHome,
          _ownedGlobalCallback,
        )) {
      AppErrorBoundary._registeredBackToHome = null;
    }
    _ownedGlobalCallback = null;
  }

  /// Logs [error] and transitions this boundary into the recovery view.
  void captureError(Object error, [StackTrace? stackTrace]) {
    AppErrorBoundary._logger.severe(
      'Captured UI error boundary exception',
      error,
      stackTrace,
    );
    if (!mounted) return;
    setState(() {
      _capturedError = error;
      _capturedStackTrace = stackTrace;
    });
  }

  /// Clears any captured error and invokes [AppErrorBoundary.onBackToHome].
  void reset() {
    if (mounted) {
      setState(() {
        _capturedError = null;
        _capturedStackTrace = null;
      });
    }
    widget.onBackToHome?.call();
  }

  @override
  Widget build(BuildContext context) {
    final error = _capturedError;
    if (error != null) {
      return AppErrorRecoveryView(
        error: error,
        stackTrace: _capturedStackTrace,
        onBackToHome: reset,
      );
    }
    return widget.child;
  }
}

/// Minimalist recovery view rendered when an unhandled rendering error occurs.
class AppErrorRecoveryView extends StatefulWidget {
  const AppErrorRecoveryView({
    required this.error,
    this.stackTrace,
    this.onBackToHome,
    this.onCopyDetails,
    super.key,
  });

  final Object error;
  final StackTrace? stackTrace;
  final VoidCallback? onBackToHome;
  final Future<void> Function(String details)? onCopyDetails;

  @override
  State<AppErrorRecoveryView> createState() => _AppErrorRecoveryViewState();
}

class _AppErrorRecoveryViewState extends State<AppErrorRecoveryView> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  String _formatDiagnosticDetails() {
    final stack = widget.stackTrace?.toString().trim();
    if (stack == null || stack.isEmpty) {
      return widget.error.toString();
    }
    return '${widget.error}\n\n$stack';
  }

  Future<void> _handleCopyDetails() async {
    final details = _formatDiagnosticDetails();
    if (widget.onCopyDetails != null) {
      await widget.onCopyDetails!(details);
    } else {
      await Clipboard.setData(ClipboardData(text: details));
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  void _handleBackToHome(BuildContext context) {
    final boundary = AppErrorBoundary.maybeOf(context);
    if (boundary != null) {
      boundary.reset();
      return;
    }
    if (widget.onBackToHome != null) {
      widget.onBackToHome!();
      return;
    }
    GoRouter.maybeOf(context)?.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors =
        Theme.of(context).extension<AppColorTokens>() ?? AppColorTokens.light;

    final title = l10n?.errorBoundaryTitle ?? 'Something went wrong';
    final subtitle = l10n?.errorBoundarySubtitle ??
        'An unexpected interface error occurred. You can copy diagnostic details or return to the home screen.';
    final copyLabel = _copied
        ? (l10n?.errorBoundaryCopied ?? 'Copied')
        : (l10n?.errorBoundaryCopyDetails ?? 'Copy details');
    final homeLabel = l10n?.errorBoundaryBackToHome ?? 'Back to Home';

    final content = Material(
      key: const Key('app_error_recovery_view'),
      color: colors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.statusRevokedSubtle,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 22,
                        color: colors.statusRevoked,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    key: const Key('error_boundary_summary'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      widget.error.toString(),
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 12,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('error_boundary_copy_button'),
                        onPressed: _handleCopyDetails,
                        icon: Icon(
                          _copied
                              ? Icons.check_rounded
                              : Icons.content_copy_rounded,
                          size: 16,
                        ),
                        label: Text(copyLabel),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.textPrimary,
                          side: BorderSide(color: colors.border),
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('error_boundary_home_button'),
                        onPressed: () => _handleBackToHome(context),
                        icon: const Icon(Icons.home_outlined, size: 16),
                        label: Text(homeLabel),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.accent,
                          foregroundColor: colors.onAccent,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (Directionality.maybeOf(context) == null) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: content,
      );
    }
    return content;
  }
}
