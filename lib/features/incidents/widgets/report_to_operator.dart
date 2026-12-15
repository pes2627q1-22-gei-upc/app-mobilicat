import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/incidents/model/transport_operator.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Obre un enllaç fora de l'app. Retorna false si no s'ha pogut obrir.
typedef LinkOpener = Future<bool> Function(Uri uri);

/// Obre l'enllaç al navegador (o al marcador, si és un telèfon).
Future<bool> openExternalLink(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object catch (error) {
    debugPrint('No s’ha pogut obrir $uri: $error');
    return false;
  }
}

/// Botó "Informar l'operador" de les fitxes de parada, línia i incidència.
class ReportToOperatorButton extends StatelessWidget {
  const ReportToOperatorButton({
    required this.transportOperator,
    super.key,
    this.openLink = openExternalLink,
    this.compact = false,
  });

  static const buttonKey = Key('report-to-operator');

  final TransportOperator transportOperator;
  final LinkOpener openLink;

  /// Versió petita, per dins de les targetes d'incidència.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      key: buttonKey,
      onPressed: () => unawaited(
        showReportToOperatorSheet(
          context,
          transportOperator,
          openLink: openLink,
        ),
      ),
      icon: Icon(Icons.campaign_outlined, size: compact ? 16 : 20),
      label: Text(tr('Informar l’operador')),
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.navyOf(context, const Color(0xFF2B3A67)),
        textStyle: TextStyle(
          fontSize: compact ? 12 : 14,
          fontWeight: FontWeight.w600,
        ),
        visualDensity: compact ? VisualDensity.compact : null,
        padding: compact ? const EdgeInsets.symmetric(horizontal: 8) : null,
        tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
      ),
    );
  }
}

/// Fitxa que explica que se surt de l'app i deixa triar el canal oficial.
Future<void> showReportToOperatorSheet(
  BuildContext context,
  TransportOperator transportOperator, {
  LinkOpener openLink = openExternalLink,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => ReportToOperatorSheet(
      transportOperator: transportOperator,
      openLink: openLink,
    ),
  );
}

class ReportToOperatorSheet extends StatelessWidget {
  const ReportToOperatorSheet({
    required this.transportOperator,
    required this.openLink,
    super.key,
  });

  static const complaintsKey = Key('operator-complaints');
  static const customerServiceKey = Key('operator-customer-service');
  static const phoneKey = Key('operator-phone');

  final TransportOperator transportOperator;
  final LinkOpener openLink;

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final opened = await openLink(uri);
    if (opened) {
      if (navigator.mounted) navigator.pop();
      return;
    }
    messenger?.showSnackBar(
      SnackBar(content: Text(tr('No s’ha pogut obrir l’enllaç.'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final operator = transportOperator;
    final phone = operator.phone;
    final phoneUri = operator.phoneUri;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Informar {0}', [operator.name]),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.navyOf(context, const Color(0xFF1E244B)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Per denunciar una incidència o una mala pràctica, fes-ho '
                'als canals oficials de {0}. Sortiràs de Mobilicat.',
                [operator.name],
              ),
              style: TextStyle(
                color: AppTheme.greyTextOf(context),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              key: complaintsKey,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.report_outlined),
              title: Text(tr('Queixes i reclamacions')),
              subtitle: Text(operator.complaintsUri.host),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => unawaited(_open(context, operator.complaintsUri)),
            ),
            ListTile(
              key: customerServiceKey,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.support_agent),
              title: Text(tr('Atenció al client')),
              subtitle: Text(operator.customerServiceUri.host),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () =>
                  unawaited(_open(context, operator.customerServiceUri)),
            ),
            if (phone != null && phoneUri != null)
              ListTile(
                key: phoneKey,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.call_outlined),
                title: Text(tr('Trucar al {0}', [phone])),
                onTap: () => unawaited(_open(context, phoneUri)),
              ),
          ],
        ),
      ),
    );
  }
}
