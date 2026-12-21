// lib/messagerie/pastille_messages.dart
// 3.21.0 — pastille du nombre de messages reçus non lus (entrée de menu « Messages » des deux interfaces).
import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import 'messagerie.dart';

/// Pastille du nombre de non-lus sur une icône (entrée de menu « Messages »).
class PastilleNonLus extends StatelessWidget {
  final Widget child;
  const PastilleNonLus({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Messagerie.instance.nonLus,
        builder: (context, n, _) => Semantics(
          label: n > 0 ? '$n message${n > 1 ? 's' : ''} non lu${n > 1 ? 's' : ''}' : null,
          child: Badge(
            key: const Key('pastille_messages'),
            isLabelVisible: n > 0,
            backgroundColor: Charte.rouge,
            textColor: Charte.blanc,
            label: Text(n > 99 ? '99+' : '$n', key: const Key('pastille_messages_nombre')),
            child: child,
          ),
        ),
      );
}
