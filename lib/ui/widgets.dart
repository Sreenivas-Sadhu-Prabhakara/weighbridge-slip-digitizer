import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/slip_check.dart';

/// Errors (must fix) and warnings (worth a look) from a slip check.
class IssueList extends StatelessWidget {
  const IssueList({required this.check, super.key});

  final SlipCheck check;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget row(SlipIssue i) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            i.blocking ? Icons.error_outline : Icons.info_outline,
            size: 20,
            color: i.blocking ? scheme.error : scheme.tertiary,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(i.message)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in [...check.errors, ...check.warnings]) row(i),
      ],
    );
  }
}

/// `label    value` on one line, value bold.
class FigureRow extends StatelessWidget {
  const FigureRow(this.label, this.value, {this.strong = false, super.key});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: t.bodyLarge)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              style: (strong ? t.titleLarge : t.titleMedium),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

/// The photo of a paper slip, if the file is still there.
class SlipPhoto extends StatelessWidget {
  const SlipPhoto({required this.path, super.key});

  final String path;

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    if (!path.startsWith('/') || !file.existsSync()) {
      return const ListTile(
        leading: Icon(Icons.image_not_supported_outlined),
        title: Text('Photo not on this phone'),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.file(file, fit: BoxFit.contain, height: 320),
    );
  }
}

/// Asks for a short reason; returns null on cancel or empty.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
}) async {
  final ctrl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const ValueKey('reason'),
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
  // Not disposed here: the dialog may still be animating out and reading it.
  return result == null || result.isEmpty ? null : result;
}

void toast(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));
