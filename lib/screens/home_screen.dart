// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:prestige_app/providers/home_settings_provider.dart';
import 'package:prestige_app/screens/personalize_home_screen.dart';
import '../providers/auth_provider.dart';
import '../providers/ip_config_provider.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';
import 'settings_screen.dart';

// Import de tous les écrans de fonctionnalités
import 'fournisseurs_screen.dart';
import 'achats_fournisseurs_screen.dart';
import 'valorisation_screen.dart';
import 'ca_credit_screen.dart';
import 'ca_comptant_screen.dart';
import 'ca_global_screen.dart';
import 'fiche_article_screen.dart';
import 'tableau_bord_ratio_screen.dart';
import 'tableau_bord_analyse_menu_screen.dart';
import 'evolution_stock_screen.dart';
import 'analyse_article_screen.dart';
import 'suivi_credit_screen.dart';
import 'annulation_vente_screen.dart';
import 'suivi_ajustement_screen.dart';
import 'retours_fournisseurs_screen.dart';
import 'stat_tva_screen.dart';
import 'suivi_20_80_screen.dart';
import 'suivi_peremption_screen.dart';
import 'suggestion_list_screen.dart';
import 'rapport_activite_screen.dart';
import 'etat_controle_achat_screen.dart';
import 'analyse_saisie_bl_screen.dart';
import 'fichier_journal_screen.dart';
import 'marge_produits_vendus_screen.dart';
import 'etat_stock_screen.dart';
import 'package:prestige_app/providers/licence_provider.dart';
import 'package:prestige_app/screens/visualisation_bl_screen.dart';

// IMPORT DE LA NOUVELLE FONCTIONNALITE
import 'recap_caisse_screen.dart';
// Module Présences (ajout : les menus existants sont inchangés).
import '../presences/presences_screen.dart';
// Messagerie entre collègues (3.21.0).
import '../messagerie/conversations_screen.dart';
import '../messagerie/messagerie.dart';
import '../messagerie/pastille_messages.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final ipProvider = Provider.of<IpConfigProvider>(context);
    final homeSettings = Provider.of<HomeSettingsProvider>(context);
    final AppUser? currentUser = authProvider.user;
    final licenceProvider = Provider.of<LicenceProvider>(context);
    final int daysLeft = licenceProvider.licence?.daysRemaining ?? 0;

    final List<Map<String, dynamic>> allFeatures = [
      {'title': 'Détail CA', 'icon': Icons.payments_outlined, 'color': Colors.green, 'screen': const CaComptantScreen()},
      {'title': 'CA Crédit', 'icon': Icons.credit_card_outlined, 'color': Colors.blue, 'screen': const CaCreditScreen()},
      {'title': 'CA Global', 'icon': Icons.receipt_long_outlined, 'color': Colors.amber.shade700, 'screen': const CaGlobalScreen()},

      // AJOUT DU NOUVEAU MENU ICI
      {'title': 'Récap de caisse', 'icon': Icons.point_of_sale_outlined, 'color': Colors.indigo, 'screen': const RecapCaisseScreen()},

      {'title': 'Rapport d\'Activité', 'icon': Icons.summarize_outlined, 'color': Colors.cyan, 'screen': const RapportActiviteScreen()},
      {'title': 'Fichier Journal', 'icon': Icons.history_edu_outlined, 'color': Colors.brown, 'screen': const FichierJournalScreen()},
      {'title': 'Etat Contrôle Achat', 'icon': Icons.fact_check_outlined, 'color': Colors.lightGreen, 'screen': const EtatControleAchatScreen()},
      {'title': 'Marge Produits Vendus', 'icon': Icons.percent_outlined, 'color': Colors.teal, 'screen': const MargeProduitsVendusScreen()},
      {'title': 'Analyse Saisies BL', 'icon': Icons.document_scanner_outlined, 'color': Colors.indigoAccent, 'screen': const AnalyseSaisieBlScreen()},
      {'title': 'Suivi Crédit', 'icon': Icons.request_quote_outlined, 'color': Colors.redAccent, 'screen': const SuiviCreditScreen()},
      {'title': 'Tableau: Analyses', 'icon': Icons.analytics_outlined, 'color': Colors.pinkAccent, 'screen': const TableauBordAnalyseMenuScreen()},
      {'title': 'Tableau: Ratios', 'icon': Icons.compare_arrows_outlined, 'color': Colors.lime.shade700, 'screen': const TableauBordRatioScreen()},
      {'title': 'Stat TVA', 'icon': Icons.pie_chart, 'color': Colors.orange, 'screen': const StatTvaScreen()},
      {'title': 'Analyse Article', 'icon': Icons.pie_chart_outline_rounded, 'color': Colors.indigo, 'screen': const AnalyseArticleScreen()},
      {'title': 'Fiche Article', 'icon': Icons.article_outlined, 'color': Colors.cyan, 'screen': const FicheArticleScreen()},
      {'title': 'Suivi 20/80', 'icon': Icons.star_border_purple500_outlined, 'color': Colors.amber, 'screen': const Suivi2080Screen()},
      {'title': 'Suivi Péremption', 'icon': Icons.warning_amber_rounded, 'color': Colors.red.shade700, 'screen': const SuiviPeremptionScreen()},
      {'title': 'Evolution Stock', 'icon': Icons.ssid_chart_outlined, 'color': Colors.brown, 'screen': const EvolutionStockScreen()},
      {'title': 'Valorisation', 'icon': Icons.inventory_2_outlined, 'color': Colors.purple, 'screen': const ValorisationScreen()},
      {'title': 'Suivi Ajustements', 'icon': Icons.rule_folder_outlined, 'color': Colors.deepPurple, 'screen': const SuiviAjustementScreen()},
      {'title': 'Fournisseurs', 'icon': Icons.people_alt_outlined, 'color': Colors.teal, 'screen': const FournisseursScreen()},
      {'title': 'Achats Fourn.', 'icon': Icons.shopping_cart_checkout_outlined, 'color': Colors.deepOrange, 'screen': const AchatsFournisseursScreen()},
      {'title': 'Retours Fournisseurs', 'icon': Icons.assignment_return_outlined, 'color': Colors.blueGrey, 'screen': const RetoursFournisseursScreen()},
      {'title': 'Suggestions', 'icon': Icons.lightbulb_outline, 'color': Colors.orange, 'screen': const SuggestionListScreen()},
      {'title': 'Annulation Ventes', 'icon': Icons.cancel_presentation_outlined, 'color': Colors.red.shade700, 'screen': const AnnulationVenteScreen()},
      {'title': 'Etat de Stock', 'icon': Icons.inventory_2_outlined, 'color': Colors.blue, 'screen': const EtatStockScreen()},
      {'title': 'Visualisation BL', 'icon': Icons.receipt_outlined, 'color': Colors.teal, 'screen': const VisualisationBlScreen()},
      // Ajouté en dernier : l'ordre et les pages des menus existants ne bougent pas ; « Personnaliser l'accueil »
      // permet de le remonter.
      {'title': 'Présences', 'icon': Icons.badge_outlined, 'color': const Color(0xFF0E7490), 'screen': const PresencesScreen()},
    ];

    // CORRECTION: Logique de tri et de filtrage robuste
    // 1. On crée une copie de toutes les fonctionnalités
    List<Map<String, dynamic>> sortedFeatures = List.from(allFeatures);

    // 2. On trie cette liste complète en fonction de l'ordre sauvegardé
    if (homeSettings.featureOrder.isNotEmpty) {
      final orderMap = { for (var i = 0; i < homeSettings.featureOrder.length; i++) homeSettings.featureOrder[i] : i };
      sortedFeatures.sort((a, b) {
        final indexA = orderMap[a['title']] ?? allFeatures.length;
        final indexB = orderMap[b['title']] ?? allFeatures.length;
        return indexA.compareTo(indexB);
      });
    }

    // 3. On crée une deuxième liste pour l'affichage en filtrant les éléments désactivés
    final List<Map<String, dynamic>> enabledAndSortedFeatures = sortedFeatures
        .where((item) => !homeSettings.disabledFeatures.contains(item['title']))
        .toList();

    // 4. On pagine la liste finale à afficher
    const int itemsPerPage = 6;
    final List<List<Map<String, dynamic>>> allPages = [];
    if (enabledAndSortedFeatures.isNotEmpty) {
      for (int i = 0; i < enabledAndSortedFeatures.length; i += itemsPerPage) {
        allPages.add(enabledAndSortedFeatures.sublist(i, i + itemsPerPage > enabledAndSortedFeatures.length ? enabledAndSortedFeatures.length : i + itemsPerPage));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Prestige Mobile - v3"),
        actions: [
          // 3.21.0 : messagerie entre collègues (si le serveur l'a), avec la pastille des non-lus.
          ValueListenableBuilder<bool?>(
            valueListenable: Messagerie.instance.disponible,
            builder: (context, dispo, _) => dispo != true
                ? const SizedBox.shrink()
                : IconButton(
                    key: const Key('accueil_messages'),
                    tooltip: TextesMessagerie.titreMenu,
                    icon: const PastilleNonLus(child: Icon(Icons.chat_bubble_outline)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConversationsScreen())),
                  ),
          ),
          Tooltip(
            message: ipProvider.useLocalIp ? 'Passer en mode Distant' : 'Passer en mode Local',
            child: Switch(
              value: ipProvider.useLocalIp,
              onChanged: (value) {
                if (!value && (ipProvider.remoteIp.isEmpty || ipProvider.remoteIp == AppConstants.defaultRemoteIp)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('L\'adresse IP distante n\'est pas configurée.'), backgroundColor: Colors.orange));
                  return;
                }
                ipProvider.setUseLocalIp(value);
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_applications_outlined),
            tooltip: 'Configuration IP',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Personnaliser l\'accueil',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  // On passe la liste complète et triée à l'écran de personnalisation
                  builder: (context) => PersonalizeHomeScreen(allItems: sortedFeatures),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () {
              Provider.of<AuthProvider>(context, listen: false).logout(context);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildWelcomeCard(context, ipProvider, currentUser?.fullName ?? 'Utilisateur'),
          // --- COMPTEUR DE LICENCE (Utilise daysLeft défini plus haut) ---
          if (daysLeft < 365)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: daysLeft < 30 ? Colors.red.withOpacity(0.1) : Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: daysLeft < 30 ? Colors.red : Colors.green),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.verified_user, size: 16, color: daysLeft < 30 ? Colors.red : Colors.green),
                    const SizedBox(width: 8),
                    Text(
                      "Licence valide : $daysLeft jours restants",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: daysLeft < 30 ? Colors.red[800] : Colors.green[800],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Text(
              'Fonctionnalités',
              style: GoogleFonts.lato(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ),
          Expanded(
            child: allPages.isEmpty
                ? const Center(child: Text("Aucune fonctionnalité activée.\nCliquez sur l'icône ✏️ pour en activer.", textAlign: TextAlign.center,))
                : PageView.builder(
              controller: _pageController,
              itemCount: allPages.length,
              onPageChanged: (index) {
                setState(() {
                  _currentPage = index;
                });
              },
              itemBuilder: (context, index) {
                return _buildFeatureGrid(allPages[index]);
              },
            ),
          ),
          if (allPages.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(allPages.length, (index) => _buildPageIndicator(index == _currentPage)),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildFeatureGrid(List<Map<String, dynamic>> items) {
    return GridView.builder(
      padding: const EdgeInsets.all(16.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12.0,
        mainAxisSpacing: 12.0,
        childAspectRatio: 1.1,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _buildMenuButton(
          context,
          title: item['title'],
          icon: item['icon'],
          color: item['color'],
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => item['screen'])),
        );
      },
    );
  }

  Widget _buildPageIndicator(bool isActive) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      margin: const EdgeInsets.symmetric(horizontal: 4.0),
      height: 8.0,
      width: isActive ? 24.0 : 8.0,
      decoration: BoxDecoration(
        color: isActive ? Theme.of(context).primaryColor : Colors.grey.shade400,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
    );
  }

  Widget _buildWelcomeCard(BuildContext context, IpConfigProvider ipProvider, String userName) {
    final theme = Theme.of(context);
    final officine = context.watch<AuthProvider>().officine;



    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.primaryColor, theme.colorScheme.secondary],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20.0),
        boxShadow: [BoxShadow(color: theme.primaryColor.withAlpha(77), blurRadius: 10, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bienvenue $userName',
            style: GoogleFonts.lato(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (officine != null)
            Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(
                officine.nomComplet,
                style: GoogleFonts.lato(fontSize: 16, color: Colors.white.withOpacity(0.9)),
              ),
            ),

        ],
      ),
    );
  }

  Widget _buildMenuButton(BuildContext context, {required String title, required IconData icon, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.0),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(14.0),
              decoration: BoxDecoration(color: color.withAlpha(38), shape: BoxShape.circle),
              child: Icon(icon, size: 32.0, color: color),
            ),
            const SizedBox(height: 12.0),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.lato(fontSize: 14.0, fontWeight: FontWeight.w600, color: Colors.black87),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}