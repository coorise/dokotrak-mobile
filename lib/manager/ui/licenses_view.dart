import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/security/license_codec.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../models/manager_models.dart';
import '../state/manager_state.dart';

class LicensesView extends StatefulWidget {
  final ManagerState manager;

  const LicensesView({super.key, required this.manager});

  @override
  State<LicensesView> createState() => _LicensesViewState();
}

class _LicensesViewState extends State<LicensesView> {
  String _search = '';
  String _filter = 'all'; // all | active | perpetual | expired | revoked
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _verifyCtrl = TextEditingController();
  ParsedLicense? _verifyResult;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _verifyCtrl.dispose();
    super.dispose();
  }

  Future<void> _showGenerateLicenseDialog() async {
    final custCtrl = TextEditingController();
    final daysCtrl = TextEditingController(text: '30');
    final countCtrl = TextEditingController(text: '1');
    final notesCtrl = TextEditingController();
    String mode = 'days'; // 'perpetual' | 'days' | 'date'
    DateTime selectedDate = DateTime.now().toUtc().add(const Duration(days: 365));
    CustomerWorkspace? linkedWs;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Generate DokoTrak License Key(s)'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Customer / Enterprise *',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  ShadInput(
                    controller: custCtrl,
                    placeholder: const Text('e.g. Sonatrach Refinery'),
                  ),
                  const SizedBox(height: 12),

                  if (widget.manager.workspaces.isNotEmpty) ...[
                    const Text('Link to Workspace (Optional)',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<String?>(
                      initialValue: linkedWs?.id,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None'),
                        ),
                        ...widget.manager.workspaces.map(
                          (w) => DropdownMenuItem<String?>(
                            value: w.id,
                            child: Text('${w.customerName} — ${w.name}'),
                          ),
                        ),
                      ],
                      onChanged: (id) {
                        setDialogState(() {
                          linkedWs = id == null
                              ? null
                              : widget.manager.workspaces
                                  .firstWhere((w) => w.id == id);
                          if (linkedWs != null && custCtrl.text.trim().isEmpty) {
                            custCtrl.text = linkedWs!.customerName;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],

                  const Text('License Duration Type',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Days'),
                        selected: mode == 'days',
                        onSelected: (_) => setDialogState(() => mode = 'days'),
                      ),
                      ChoiceChip(
                        label: const Text('Specific Date (UTC)'),
                        selected: mode == 'date',
                        onSelected: (_) => setDialogState(() => mode = 'date'),
                      ),
                      ChoiceChip(
                        label: const Text('Perpetual (Unlimited)'),
                        selected: mode == 'perpetual',
                        onSelected: (_) =>
                            setDialogState(() => mode = 'perpetual'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (mode == 'days') ...[
                    Row(
                      children: [
                        Expanded(
                          child: ShadInput(
                            controller: daysCtrl,
                            keyboardType: TextInputType.number,
                            placeholder: const Text('30'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        for (final preset in [30, 90, 365])
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () => setDialogState(
                                  () => daysCtrl.text = '$preset'),
                              child: Text('${preset}d'),
                            ),
                          ),
                      ],
                    ),
                  ] else if (mode == 'date') ...[
                    Row(
                      children: [
                        Text(
                          'Expires UTC: ${DateFormat('yyyy-MM-dd').format(selectedDate)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 12),
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime.now(),
                              lastDate: DateTime(2099),
                            );
                            if (picked != null) {
                              setDialogState(() => selectedDate = picked);
                            }
                          },
                          child: const Text('Pick Date'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Batch Count (1-50)',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            ShadInput(
                              controller: countCtrl,
                              keyboardType: TextInputType.number,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Notes (Optional)',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            ShadInput(
                              controller: notesCtrl,
                              placeholder: const Text('Invoice #, contact...'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ShadButton(
              onPressed: () async {
                final cust = custCtrl.text.trim().isEmpty
                    ? 'Customer'
                    : custCtrl.text.trim();
                final count = int.tryParse(countCtrl.text.trim()) ?? 1;
                final days = int.tryParse(daysCtrl.text.trim()) ?? 30;
                Navigator.pop(ctx);
                final created = await widget.manager.generateLicenses(
                  customerName: cust,
                  workspace: linkedWs,
                  isPerpetual: mode == 'perpetual',
                  durationDays: mode == 'days' ? days : null,
                  expiresAtUtc: mode == 'date' ? selectedDate : null,
                  count: count,
                  notes: notesCtrl.text,
                );
                if (!mounted) return;
                if (created.length == 1) {
                  await Clipboard.setData(ClipboardData(text: created.first.key));
                }
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      created.length == 1
                          ? 'Generated & copied: ${created.first.key}'
                          : 'Generated ${created.length} license keys.',
                    ),
                  ),
                );
              },
              leading: const Icon(LucideIcons.keyRound, size: 14),
              child: const Text('Generate'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportCsv() async {
    final buf = StringBuffer(
      'key,customer,workspace,type,status,expires_utc,issued_utc,notes\n',
    );
    for (final l in widget.manager.licenses) {
      final exp = l.isPerpetual
          ? 'UNLIMITED'
          : (l.expiresAtMs != null
              ? DateTime.fromMillisecondsSinceEpoch(l.expiresAtMs!, isUtc: true)
                  .toIso8601String()
              : '');
      final iss =
          DateTime.fromMillisecondsSinceEpoch(l.issuedAtMs, isUtc: true)
              .toIso8601String();
      buf.writeln(
        '"${l.key}","${l.customerName}","${l.workspaceName ?? ''}","${l.isPerpetual ? 'perpetual' : 'expiring'}","${l.effectiveStatus}","$exp","$iss","${l.notes.replaceAll('"', '""')}"',
      );
    }
    final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Export License Registry CSV',
      fileName: 'dokotrak_licenses.csv',
      bytes: bytes,
    );
    if (savedUri == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Exported CSV to ${savedUri.toFilePath()}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final q = _search.trim().toLowerCase();

    final filtered = widget.manager.licenses.where((l) {
      if (_filter == 'active' && l.effectiveStatus != 'active') return false;
      if (_filter == 'perpetual' && !l.isPerpetual) return false;
      if (_filter == 'expired' && l.effectiveStatus != 'expired') return false;
      if (_filter == 'revoked' && l.effectiveStatus != 'revoked') return false;
      if (q.isEmpty) return true;
      return '${l.key} ${l.customerName} ${l.workspaceName ?? ''} ${l.notes}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return ResponsiveCenter(
      maxWidth: 1360,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'License Key Manager (${widget.manager.licenses.length})',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Generate, verify, copy, and track offline HMAC-SHA256 DKTK activation keys directly from the UI (no CLI required).',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ShadButton.outline(
                    onPressed:
                        widget.manager.licenses.isEmpty ? null : _exportCsv,
                    leading: const Icon(LucideIcons.fileSpreadsheet, size: 15),
                    child: const Text('Export CSV'),
                  ),
                  ShadButton(
                    onPressed: _showGenerateLicenseDialog,
                    leading: const Icon(LucideIcons.keyRound, size: 15),
                    child: const Text('Generate License'),
                  ),
                ],
              ),
            ],
          ),
        const SizedBox(height: 16),

        // Live Key Verifier Card
        ShadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Verify Any Activation Key',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ShadInput(
                      controller: _verifyCtrl,
                      placeholder:
                          const Text('Paste DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ShadButton.outline(
                    onPressed: () {
                      setState(() {
                        _verifyResult = widget.manager
                            .verifyLicenseKey(_verifyCtrl.text.trim());
                      });
                    },
                    leading: const Icon(LucideIcons.shieldCheck, size: 14),
                    child: const Text('Verify'),
                  ),
                ],
              ),
              if (_verifyResult != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (_verifyResult!.isValid
                            ? AppTheme.accentEmerald
                            : Colors.redAccent)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _verifyResult!.isValid
                        ? 'VALID — ${_verifyResult!.isUnlimited ? 'Perpetual (Unlimited)' : 'Expires ${_verifyResult!.expiresAtUtc?.toIso8601String()}'} (Serial: ${_verifyResult!.serialHex})'
                        : 'INVALID — Status: ${_verifyResult!.status.name}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _verifyResult!.isValid
                          ? AppTheme.accentEmerald
                          : Colors.redAccent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Search & Filter Bar
        Row(
          children: [
            Expanded(
              child: ShadInput(
                controller: _searchCtrl,
                placeholder: const Text('Search by key, customer, workspace...'),
                leading: const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(LucideIcons.search, size: 15),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            const SizedBox(width: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final f in [
                  ('all', 'All'),
                  ('active', 'Active'),
                  ('perpetual', 'Perpetual'),
                  ('expired', 'Expired'),
                  ('revoked', 'Revoked'),
                ])
                  ChoiceChip(
                    label: Text(f.$2, style: const TextStyle(fontSize: 11)),
                    selected: _filter == f.$1,
                    onSelected: (_) => setState(() => _filter = f.$1),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          ShadCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  'No license keys match the current filter.',
                  style: TextStyle(color: theme.colorScheme.mutedForeground),
                ),
              ),
            ),
          )
        else
          ...filtered.map((lic) {
            final status = lic.effectiveStatus;
            final color = status == 'active'
                ? AppTheme.accentEmerald
                : (status == 'revoked' ? Colors.redAccent : Colors.orangeAccent);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(LucideIcons.keyRound, size: 17, color: color),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SelectableText(
                              lic.key,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                status.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            lic.customerName,
                            if (lic.workspaceName != null)
                              'Workspace: ${lic.workspaceName}',
                            lic.isPerpetual
                                ? 'Perpetual'
                                : 'Expires: ${lic.expiresAtMs != null ? fmt.format(DateTime.fromMillisecondsSinceEpoch(lic.expiresAtMs!, isUtc: true)) : '-'} UTC',
                            if (lic.notes.isNotEmpty) lic.notes,
                          ].join(' • '),
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy license key',
                    icon: const Icon(LucideIcons.copy, size: 16),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: lic.key));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied ${lic.key}')),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: lic.status == 'revoked' ? 'Restore' : 'Revoke',
                    icon: Icon(
                      lic.status == 'revoked'
                          ? LucideIcons.rotateCcw
                          : LucideIcons.ban,
                      size: 16,
                      color: Colors.orangeAccent,
                    ),
                    onPressed: () => widget.manager.toggleRevokeLicense(lic.id),
                  ),
                  IconButton(
                    tooltip: 'Delete record',
                    icon: const Icon(LucideIcons.trash2,
                        size: 16, color: Colors.redAccent),
                    onPressed: () => widget.manager.deleteLicenseRecord(lic.id),
                  ),
                ],
              ),
            );
          }),
      ],
      ),
    );
  }
}
