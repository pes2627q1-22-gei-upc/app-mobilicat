import 'package:flutter/widgets.dart';

/// Fora de la web no hi ha botó de Google Identity Services.
class GoogleWebButton extends StatelessWidget {
  const GoogleWebButton({super.key});

  @override
  Widget build(BuildContext context) {
    throw UnsupportedError('GoogleWebButton only exists on the web.');
  }
}
