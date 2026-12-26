import 'package:flutter/material.dart';

import '../services/device_link.dart';
import '../state/greenhouse_controller.dart';
import '../theme/app_theme.dart';
import 'describe.dart';

/// Widest a single column of content gets before it stops growing.
const kColumnWidth = 640.0;

/// Page padding plus a cap on line length on tablets and the web.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.maxWidth = kColumnWidth,
  });

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Two blocks next to each other when there is room, stacked otherwise.
class SideBySide extends StatelessWidget {
  const SideBySide({
    super.key,
    required this.first,
    required this.second,
    this.firstTitle,
  });

  final Widget first;
  final Widget second;

  /// Heading for [first] when it has to line up with a titled [second].
  final String? firstTitle;

  static const _rowFrom = 760.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _rowFrom
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, second],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (firstTitle case final title?) SectionTitle(title),
                    first,
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(child: second),
            ],
          ),
  );
}

/// A plain surface that groups related content.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Theme.of(context).colorScheme.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 32, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

enum NoticeTone { info, warning, error }

/// An inline message with an icon and, optionally, one action.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.tone,
    required this.message,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final NoticeTone tone;
  final String message;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = GreenhouseColors.of(context);
    final text = Theme.of(context).textTheme;
    final (background, foreground, icon) = switch (tone) {
      NoticeTone.info => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        Icons.info_outline,
      ),
      NoticeTone.warning => (
        colors.warningContainer,
        colors.onWarningContainer,
        Icons.warning_amber_rounded,
      ),
      NoticeTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        Icons.error_outline,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Panel(
        color: background,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: foreground, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: text.titleMedium?.copyWith(color: foreground),
                  ),
                  if (detail != null)
                    Text(
                      detail!,
                      style: text.bodyMedium?.copyWith(color: foreground),
                    ),
                  if (actionLabel != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: foreground,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: onAction,
                        child: Text(actionLabel!),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown where a screen has nothing to display yet, with the way forward.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// Says how the app is connected, and opens the connection screen.
class ConnectionChip extends StatelessWidget {
  const ConnectionChip({
    super.key,
    required this.phase,
    required this.kind,
    required this.onPressed,
  });

  final ConnectionPhase phase;
  final LinkKind? kind;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = GreenhouseColors.of(context);
    final (label, lamp) = switch (phase) {
      ConnectionPhase.offline => ('Not connected', scheme.outline),
      ConnectionPhase.connecting => ('Connecting', colors.warning),
      ConnectionPhase.interrupted => ('Reconnecting', colors.warning),
      ConnectionPhase.live => (
        kind == LinkKind.demo ? 'Demo data' : describeLink(kind!),
        colors.watering,
      ),
    };
    return Semantics(
      button: true,
      label: 'Connection: $label',
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: lamp,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(label, style: Theme.of(context).textTheme.labelMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs a device command and explains it in a snack bar if it fails.
Future<bool> runCommand(
  BuildContext context,
  Future<void> Function() command,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await command();
    return true;
  } on LinkException catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.toString())));
    return false;
  }
}
