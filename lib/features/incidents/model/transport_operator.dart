/// Operadors de transport amb els seus canals oficials d'atenció al client.
///
/// Mobilicat no tramita queixes: només porta l'usuari a la web oficial de
/// l'operador perquè hi denunciï la incidència o la mala pràctica.
///
/// Enllaços revisats el desembre de 2026. Si algun canvia, s'actualitza
/// aquí (és l'única font).
enum TransportOperator {
  tmb(
    name: 'TMB',
    complaintsUrl: 'https://www.tmb.cat/ca/atencio-al-client/gestions/queixes-reclamacions-suggeriments',
    customerServiceUrl: 'https://www.tmb.cat/ca/atencio-al-client',
    phone: '900 701 149',
  ),
  fgc(
    name: 'FGC',
    complaintsUrl: 'https://www.fgc.cat/atencio-al-client/reclamacions/',
    customerServiceUrl: 'https://www.fgc.cat/atencio-al-client/',
    phone: '900 90 15 15',
  ),
  rodalies(
    name: 'Rodalies de Catalunya',
    complaintsUrl: 'https://rodalies.gencat.cat/ca/atencio_al_client/consultes_i_reclamacions/',
    customerServiceUrl: 'https://rodalies.gencat.cat/ca/atencio_al_client/',
    phone: '900 410 041',
  ),
  amb(
    name: 'AMB',
    complaintsUrl:
        'https://www.amb.cat/ca/web/amb/seu-electronica/suggeriments-i-queixes',
    customerServiceUrl: 'https://www.ambmobilitat.cat/Principales/AtencionCliente.aspx?idioma=1',
  ),

  /// Bus interurbà: el porten moltes empreses concessionàries, així que es
  /// va al canal de queixes de consum de la Generalitat.
  generalitat(
    name: 'Generalitat de Catalunya',
    complaintsUrl: 'https://web.gencat.cat/ca/seu-electronica/tramitacio/4197-queixa--reclamacio-i-denuncia-de-consum',
    customerServiceUrl: 'https://web.gencat.cat/ca/contacte/',
    phone: '012',
  );

  TransportOperator({
    required this.name,
    required this.complaintsUrl,
    required this.customerServiceUrl,
    this.phone,
  });

  /// Nom de l'operador tal com el coneix l'usuari.
  final String name;

  /// Pàgina oficial de queixes i reclamacions.
  final String complaintsUrl;

  /// Pàgina oficial d'atenció al client.
  final String customerServiceUrl;

  /// Telèfon d'atenció al client, si n'hi ha un de públic.
  final String? phone;

  Uri get complaintsUri => Uri.parse(complaintsUrl);

  Uri get customerServiceUri => Uri.parse(customerServiceUrl);

  Uri? get phoneUri {
    final number = phone?.replaceAll(' ', '');
    return number == null ? null : Uri(scheme: 'tel', path: number);
  }

  /// Operador a partir del sourceId de `GET /providers` (p. ex. `tmb:tmb`,
  /// `fgc:fgc`, `renfe:1071VC`, `amb:44`). Null si no el coneixem.
  static TransportOperator? fromSourceId(String? agencySourceId) {
    final feed = agencySourceId?.split(':').first.trim().toLowerCase();
    switch (feed) {
      case 'tmb':
        return TransportOperator.tmb;
      case 'fgc':
        return TransportOperator.fgc;
      case 'renfe':
        return TransportOperator.rodalies;
      case 'amb':
        return TransportOperator.amb;
      case 'generalitat':
        return TransportOperator.generalitat;
      default:
        return null;
    }
  }
}
