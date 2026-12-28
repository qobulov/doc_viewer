import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../file_manager/folder_entry.dart' show formatDate;
import '../file_manager/local_file.dart';
import '../viewer/pdf_dialogs.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'pfx_reader.dart';

/// Whose certificate it is and how long it works. Never shows the key.
class CertificateViewer extends StatefulWidget {
  const CertificateViewer({super.key, required this.file});

  final LocalFile file;

  @override
  State<CertificateViewer> createState() => _CertificateViewerState();
}

class _CertificateViewerState extends State<CertificateViewer> {
  CertificateFile? _content;
  Localized? _problem;

  /// Files without a password have an empty one.
  @override
  void initState() {
    super.initState();
    _read('');
  }

  Future<void> _read(String password) async {
    setState(() => _problem = null);
    CertificateFile? content;
    Localized? problem;
    try {
      content = await readCertificates(widget.file.path, password);
    } on WrongPasswordException {
      if (mounted) await _ask(isAgain: password.isNotEmpty);
      return;
    } on UnknownProtectionException {
      problem = (l10n) => l10n.unknownProtection;
    } catch (_) {
      problem = (l10n) => l10n.maybeDamaged;
    }
    if (!mounted) return;
    setState(() {
      _content = content;
      _problem = problem;
    });
  }

  Future<void> _ask({bool isAgain = false}) async {
    final password = await askPassword(
      context,
      title: isAgain
          ? context.l10n.wrongPassword
          : context.l10n.certificateProtected,
    );
    if (!mounted) return;
    if (password == null) {
      setState(() => _problem = (l10n) => l10n.needsPassword);
    } else {
      await _read(password);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ViewerScaffold(hasFullScreen: false, file: widget.file, body: _body());

  Widget _body() {
    if (_problem case final problem?) {
      return ViewerMessage(
        icon: AppIcons.lockOutline,
        title: context.l10n.cannotOpenCertificate,
        detail: problem(context.l10n),
        action: FilledButton(
          onPressed: _ask,
          child: Text(context.l10n.enterPassword),
        ),
      );
    }
    final content = _content;
    if (content == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          for (final certificate in content.certificates)
            _CertificateCard(certificate),
          if (content.certificates.isEmpty)
            ListTile(title: Text(context.l10n.noCertificate)),
          if (content.hasKey)
            ListTile(
              leading: Icon(AppIcons.key),
              title: Text(context.l10n.hasPrivateKey),
              subtitle: Text(context.l10n.keyWarning),
            ),
        ],
      ),
    );
  }
}

class _CertificateCard extends StatelessWidget {
  const _CertificateCard(this.certificate);

  final Certificate certificate;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Certificate.nameOf(certificate.owner) ?? context.l10n.certificate,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _Validity(certificate),
            const Divider(height: 32),
            for (final part in certificate.owner)
              _Row(_label(context.l10n, part.name), part.value),
            _Row(context.l10n.certificateNumber, certificate.serial),
            const Divider(height: 32),
            Text(context.l10n.issuedBy, style: text.titleMedium),
            const SizedBox(height: 4),
            for (final part in certificate.issuer)
              _Row(_label(context.l10n, part.name), part.value),
          ],
        ),
      ),
    );
  }
}

/// The names that the reader gives to the parts; an unknown one is a number.
String _label(AppLocalizations l10n, String name) => switch (name) {
  'Name' => l10n.personName,
  'Surname' => l10n.personSurname,
  'Given name' => l10n.personGivenName,
  'Serial number' => l10n.personSerial,
  'Country' => l10n.personCountry,
  'City' => l10n.personCity,
  'Region' => l10n.personRegion,
  'Address' => l10n.personAddress,
  'Organization' => l10n.personOrganization,
  'Department' => l10n.personDepartment,
  'Position' => l10n.personPosition,
  'Activity' => l10n.personActivity,
  'Email' => l10n.personEmail,
  'User ID (INN)' => l10n.personInn,
  'Domain' => l10n.personDomain,
  'Organization INN' => l10n.organizationInn,
  _ => name,
};

class _Validity extends StatelessWidget {
  const _Validity(this.certificate);

  final Certificate certificate;

  static String _date(DateTime? time) => time == null
      ? '?'
      : formatDate(time.millisecondsSinceEpoch).split(' ').first;

  @override
  Widget build(BuildContext context) {
    final Certificate(:validFrom, :validTo) = certificate;
    final now = DateTime.now();
    final colors = Theme.of(context).colorScheme;
    final (icon, color, state) = validTo == null || now.isAfter(validTo)
        ? (AppIcons.cancel, colors.error, context.l10n.expired)
        : validFrom != null && now.isBefore(validFrom)
        ? (AppIcons.schedule, colors.tertiary, context.l10n.notValidYet)
        : (
            AppIcons.checkCircle,
            const Color(0xFF38894A),
            context.l10n.daysLeft(validTo.difference(now).inDays),
          );
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text('$state\n${_date(validFrom)} – ${_date(validTo)}'),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.name, this.value);

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            name,
            style: TextStyle(color: Theme.of(context).colorScheme.outline),
          ),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
