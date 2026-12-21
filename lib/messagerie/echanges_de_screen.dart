// lib/messagerie/echanges_de_screen.dart
// 3.21.0 — écran E5 « Échanges de… » (pharmacien, administrateur : `voitTout` du profil) : choix d'un collègue
// (`GET utilisateurs?query=`), puis ses conversations (`conversations?de=`) et ses fils (`fil?avec=&de=`) en LECTURE
// SEULE : aucune zone de saisie, aucun appel `lus` ni `lu` (rien n'est marqué lu). Le serveur vérifie le droit : un
// refus `{success:false, interdit:true}` est affiché tel quel, sans déconnexion.
import 'dart:async';

import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import '../nouvelle_interface/modules/commun.dart';
import 'conversations_screen.dart';
import 'messagerie.dart';
import 'messagerie_api.dart';
import 'messagerie_modeles.dart';

class EchangesDeScreen extends StatefulWidget {
  const EchangesDeScreen({super.key});

  @override
  State<EchangesDeScreen> createState() => _EchangesDeScreenState();
}

class _EchangesDeScreenState extends State<EchangesDeScreen> {
  final _recherche = TextEditingController();
  Timer? _antiRebond;
  List<UtilisateurMessagerie>? _liste;
  Object? _erreur;
  int _numero = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    _antiRebond?.cancel();
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final n = ++_numero;
    setState(() => _erreur = null);
    try {
      final l = await MessagerieApi.utilisateurs(context, _recherche.text.trim(), evolue: Messagerie.instance.evolue);
      final moi = Messagerie.instance.profil?.moi;
      if (mounted && n == _numero) setState(() => _liste = [for (final u in l) if (u.id != moi) u]);
    } catch (e) {
      if (mounted && n == _numero) setState(() => _erreur = e);
    }
  }

  void _surSaisie(String _) {
    _antiRebond?.cancel();
    _antiRebond = Timer(const Duration(milliseconds: 400), _charger);
  }

  @override
  Widget build(BuildContext context) {
    final l = _liste;
    return Scaffold(
      backgroundColor: Charte.page,
      appBar: AppBar(title: const Text(TextesMessagerie.echangesDe)),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const BandeauLectureSeule(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const Key('echanges_recherche'),
            controller: _recherche,
            onChanged: _surSaisie,
            onSubmitted: (_) => _charger(),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'Choisir un collègue', prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: ListView(key: const Key('echanges_liste'), children: [
            if (_erreur != null)
              ErreurMessagerie(erreur: _erreur!, reessayer: _charger)
            else if (l == null)
              const EtatChargement()
            else if (l.isEmpty)
              const EtatVide(titre: 'Aucun collègue trouvé', icone: Icons.person_search_outlined)
            else
              for (final u in l)
                Material(
                  color: Charte.blanc,
                  child: InkWell(
                    key: Key('echanges_utilisateur_${u.id}'),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => ConversationsScreen(de: u.id, nomDe: u.nom))),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Charte.grisClair))),
                      child: Row(children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: Charte.bleuClair,
                          child: Text(initiale(u.nom), style: const TextStyle(color: Charte.navy, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(u.nom, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Charte.encre))),
                        const Icon(Icons.chevron_right, color: Charte.gris),
                      ]),
                    ),
                  ),
                ),
          ]),
        ),
      ]),
    );
  }
}
