// lib/messagerie/nouveau_message_screen.dart
// 3.21.0 — écran E3 « Nouveau message » : recherche d'un collègue ou d'un groupe (`GET destinataires?query=`, 50
// groupes et 100 collègues au plus), avec le nombre de membres actifs d'un groupe ; le choix ouvre l'écran E2.
// Aucune gestion des groupes sur le téléphone (création, modification : web seulement, décision du pharmacien).
import 'dart:async';

import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import '../nouvelle_interface/modules/commun.dart';
import 'conversations_screen.dart';
import 'fil_screen.dart';
import 'messagerie.dart';
import 'messagerie_api.dart';
import 'messagerie_modeles.dart';

class NouveauMessageScreen extends StatefulWidget {
  const NouveauMessageScreen({super.key});

  @override
  State<NouveauMessageScreen> createState() => _NouveauMessageScreenState();
}

class _NouveauMessageScreenState extends State<NouveauMessageScreen> {
  final _recherche = TextEditingController();
  Timer? _antiRebond;
  List<Destinataire>? _liste;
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
    final q = _recherche.text.trim();
    setState(() => _erreur = null);
    try {
      final l = await MessagerieApi.destinataires(context, q, evolue: Messagerie.instance.evolue);
      if (mounted && n == _numero) setState(() => _liste = l);
    } catch (e) {
      if (mounted && n == _numero) setState(() => _erreur = e);
    }
  }

  void _surSaisie(String _) {
    setState(() {});
    _antiRebond?.cancel();
    _antiRebond = Timer(const Duration(milliseconds: 400), _charger);
  }

  void _choisir(Destinataire d) {
    final ecran = d.groupe ? FilScreen.groupe(id: d.id, nom: d.nom, membres: d.membres) : FilScreen.collegue(avec: d.id, nom: d.nom);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    final l = _liste;
    return Scaffold(
      backgroundColor: Charte.page,
      appBar: AppBar(title: const Text(TextesMessagerie.nouveauMessage)),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const Key('nouveau_recherche'),
            controller: _recherche,
            autofocus: true,
            onChanged: _surSaisie,
            onSubmitted: (_) => _charger(),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'Collègue ou groupe', prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: ListView(key: const Key('nouveau_liste'), children: [
            if (_erreur != null)
              ErreurMessagerie(erreur: _erreur!, reessayer: _charger)
            else if (l == null)
              const EtatChargement()
            else if (l.isEmpty)
              const EtatVide(titre: 'Aucun collègue ni groupe trouvé', icone: Icons.person_search_outlined)
            else
              for (final d in l)
                Material(
                  color: Charte.blanc,
                  child: InkWell(
                    key: Key('destinataire_${d.cle}'),
                    onTap: () => _choisir(d),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 60),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Charte.grisClair))),
                      child: Row(children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: d.groupe ? Charte.ambreClair : Charte.bleuClair,
                          child: d.groupe
                              ? const Icon(Icons.groups_outlined, color: Charte.ambreTexte)
                              : Text(initiale(d.nom), style: const TextStyle(color: Charte.navy, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(d.nom, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Charte.encre)),
                            if (d.groupe)
                              Text('${d.membres} membre${d.membres > 1 ? 's' : ''} actif${d.membres > 1 ? 's' : ''}',
                                  style: const TextStyle(fontSize: 14, color: Charte.gris)),
                          ]),
                        ),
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
