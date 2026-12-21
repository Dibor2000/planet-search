import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_tooltip.dart';

/// Hero search input with visible focus border, clear button, and Escape key handling.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    this.controller,
    this.focusNode,
    this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.trailing,
    this.clearTooltip,
    this.semanticLabel,
    this.autofocus = false,
    this.enabled = true,
    this.compact = false,
    super.key,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;
  final String? clearTooltip;
  final String? semanticLabel;
  final bool autofocus;
  final bool enabled;
  final bool compact;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _internalController;
  FocusNode? _internalFocusNode;
  bool _isFocused = false;
  bool _hasText = false;

  TextEditingController get _controller =>
      widget.controller ?? _internalController!;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController();
    }
    if (widget.focusNode == null) {
      _internalFocusNode = FocusNode();
    }
    _hasText = _controller.text.isNotEmpty;
    _controller.addListener(_handleTextChanged);
    _focusNode.addListener(_handleFocusChanged);
    _isFocused = _focusNode.hasFocus;
  }

  @override
  void didUpdateWidget(covariant AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_handleTextChanged);
      _internalController?.removeListener(_handleTextChanged);
      if (widget.controller == null && _internalController == null) {
        _internalController = TextEditingController();
      }
      _hasText = _controller.text.isNotEmpty;
      _controller.addListener(_handleTextChanged);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChanged);
      _internalFocusNode?.removeListener(_handleFocusChanged);
      if (widget.focusNode == null && _internalFocusNode == null) {
        _internalFocusNode = FocusNode();
      }
      _focusNode.addListener(_handleFocusChanged);
      _isFocused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _focusNode.removeListener(_handleFocusChanged);
    _internalController?.dispose();
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  void _handleFocusChanged() {
    final focused = _focusNode.hasFocus;
    if (focused != _isFocused) {
      setState(() => _isFocused = focused);
    }
  }

  void _clearSearch() {
    if (_controller.text.isNotEmpty) {
      _controller.clear();
      widget.onChanged?.call('');
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _clearSearch();
      _focusNode.unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final Widget clearButton = AppTooltip(
      message: widget.clearTooltip ?? 'Clear',
      child: Semantics(
        button: true,
        label: widget.clearTooltip ?? 'Clear',
        child: InkWell(
          onTap: _clearSearch,
          borderRadius: BorderRadius.circular(radii.pill),
          child: Padding(
            padding: EdgeInsets.all(spacing.xs + 2),
            child: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );

    return Semantics(
      textField: true,
      label: widget.semanticLabel ?? widget.hintText,
      child: Focus(
        onKeyEvent: _handleKeyEvent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          constraints: BoxConstraints(minHeight: widget.compact ? 42 : 54),
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? spacing.sm + 4 : spacing.md,
          ),
          decoration: BoxDecoration(
            color: widget.enabled ? colors.surface : colors.surfaceElevated,
            borderRadius: BorderRadius.circular(radii.lg),
            border: Border.all(
              color: _isFocused ? colors.accent : colors.border,
              width: _isFocused ? 1.5 : 1.0,
            ),
            boxShadow: _isFocused
                ? <BoxShadow>[
                    BoxShadow(
                      color: colors.accent.withValues(alpha: 0.16),
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.search_rounded,
                size: 20,
                color: _isFocused ? colors.accent : colors.textMuted,
              ),
              SizedBox(width: spacing.sm + spacing.xs),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  textInputAction: TextInputAction.search,
                  style: textTheme.bodyLarge?.copyWith(
                    color: widget.enabled
                        ? colors.textPrimary
                        : colors.textMuted,
                  ),
                  cursorColor: colors.accent,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    hintStyle: textTheme.bodyLarge?.copyWith(
                      color: colors.textMuted,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: widget.compact ? spacing.xs + 2 : spacing.md,
                    ),
                  ),
                ),
              ),
              if (_hasText && widget.enabled) ...<Widget>[
                SizedBox(width: spacing.xs),
                clearButton,
              ],
              if (widget.trailing != null) ...<Widget>[
                SizedBox(width: spacing.sm),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
