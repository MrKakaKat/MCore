import 'dart:io' show Platform;

import 'package:flutter/material.dart';

/// A group of a tab that folds: its title (a dot when it is in use), open
/// or shut - remembered (by `id`) while the app runs.
class FoldGroup extends StatefulWidget {
  final String id;
  final String title;
  final bool inUse;

  /// Open the first time it shows (else: open when in use).
  final bool initiallyOpen;
  final List<Widget> children;
  const FoldGroup(
      {super.key,
      required this.id,
      required this.title,
      this.inUse = false,
      this.initiallyOpen = false,
      required this.children});

  /// Groups start folded as said (tests: all open).
  static bool foldByDefault = !Platform.environment.containsKey('FLUTTER_TEST');
  static final Map<String, bool> _open = {};

  @override
  State<FoldGroup> createState() => _FoldGroupState();
}

class _FoldGroupState extends State<FoldGroup> {
  bool get _isOpen =>
      FoldGroup._open[widget.id] ?? (widget.inUse || widget.initiallyOpen || !FoldGroup.foldByDefault);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: scheme.surfaceContainerHigh.withValues(alpha: widget.inUse ? 0.7 : 0.4),
        borderRadius: BorderRadius.circular(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            key: ValueKey('fold-${widget.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => FoldGroup._open[widget.id] = !_isOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.inUse ? scheme.primary : Colors.transparent,
                    border: Border.all(color: widget.inUse ? scheme.primary : Colors.grey),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
                Icon(_isOpen ? Icons.expand_less : Icons.expand_more, size: 20),
              ]),
            ),
          ),
          if (_isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
            ),
        ]),
      ),
    );
  }
}
