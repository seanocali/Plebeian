import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/strings.g.dart';
import '../services/file_picker_service.dart';
import '../utils/app_version.dart';
import '../utils/dialogs.dart';
import '../utils/external_url.dart';
import '../utils/log_redaction_manager.dart';
import '../utils/snackbar_helper.dart';
import 'dialog_action_button.dart';

const _issuePath = '/seanocali/Plebeian/issues/new';

/// Only the version goes into the issue form. Logs can contain private media
/// titles and file paths even after redaction, so sharing is a separate choice.
Uri problemReportUri(AppVersion version) =>
    Uri.https('github.com', _issuePath, {'template': 'bug_report.yml', 'plebeian-version': version.label});

Future<void> showProblemReport(BuildContext context, String diagnostics) {
  final report = LogRedactionManager.redact(diagnostics);
  final lines = report.split('\n');
  return showScopedDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.logs.reportProblem),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.logs.reviewReport),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: ListView.builder(
                primary: false,
                itemCount: lines.length,
                itemBuilder: (_, index) =>
                    Text(lines[index], style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        DialogActionButton(autofocus: true, label: t.common.close, onPressed: () => Navigator.of(ctx).pop()),
        DialogActionButton(
          label: t.logs.copyLogs,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: report));
            if (ctx.mounted) showSuccessSnackBar(ctx, t.messages.logsCopied);
          },
        ),
        if (!isTvosRunner) DialogActionButton(label: t.logs.saveLogs, onPressed: () => _saveReport(ctx, report)),
        DialogActionButton(label: t.logs.openIssue, isPrimary: true, onPressed: () => _openIssue(ctx)),
      ],
    ),
  );
}

Future<void> _saveReport(BuildContext context, String report) async {
  try {
    final path = await FilePickerService.instance.saveFile(
      dialogTitle: t.logs.saveLogs,
      fileName: 'plebeian-diagnostics.txt',
      bytes: utf8.encode(report),
      mimeType: 'text/plain',
      allowedExtensions: const ['txt'],
    );
    if (path != null && context.mounted) showSuccessSnackBar(context, t.logs.saved);
  } catch (_) {
    if (context.mounted) showErrorSnackBar(context, t.settings.saveFailed);
  }
}

Future<void> _openIssue(BuildContext context) async {
  final uri = problemReportUri(await AppVersion.current());
  if (!context.mounted) return;
  if (!isTvosRunner && await openExternalUrl(uri)) return;
  if (!context.mounted) return;
  await showScopedDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.logs.openIssue),
      content: SelectableText(uri.toString()),
      actions: [DialogActionButton(autofocus: true, label: t.common.close, onPressed: () => Navigator.of(ctx).pop())],
    ),
  );
}
