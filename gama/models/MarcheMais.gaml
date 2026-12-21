/**
 * Name: MarcheMais
 * Description: Modèle multi-agents (ABM) du marché du maïs blanc au Burkina Faso
 *              avec intermédiaires traditionnels, IA à règles et IA pilotés par LLM.
 */
model MarcheMais

global {
// --- Paramètres expérimentaux ---
	int graine <- 101;
	string scenario_nom <- "S0_trad";
	int nb_producteurs <- 150;
	int nb_acheteurs_ville <- 20;
	int nb_acheteurs_locaux <- 10;
	int nb_traders <- 10;
	float part_ia <- 0.0 min: 0.0 max: 1.0;
	string mode_ia <- "regle" among: ["regle", "ensemble", "heterogene", "llm_1", "llm_2", "llm_3"];
	float part_informes <- 0.30 min: 0.0 max: 1.0;
	float cout_transport_km <- 0.14 min: 0.04 max: 0.35;
	float perte_stockage <- 0.003 min: 0.0 max: 0.02;
	float choc_rendement <- 0.0 min: -0.5 max: 0.3;
	float choc_transport <- 0.0 min: 0.0 max: 1.0;

	// Scénario S4 : régulation publique SONAGESS (ventes à prix social en soudure)
	bool actif_sonagess <- false;
	int sonagess_on <- 0;
	float prix_social_sonagess <- 220.0;
	float stock_sonagess_annuel <- 25000.0;
	int duree_recolte <- 12;
	int duree_sim <- 104;
	bool activer_sorties <- true;
	string dossier_sortie <- "../../results/runs/";

	// --- Références aux marchés et variables de suivi ---
	marche m_prod;
	marche m_bobo;
	marche m_ouaga;
	regulateur_sonagess reg_sonagess;

	// Tables de décisions LLM chargées depuis CSV
	map<string, float> llm_marge <- [];
	map<string, float> llm_frac_cap <- [];
	map<string, float> llm_destock <- [];
	list<string> profils_heterogenes <- ["llm_1", "llm_2", "llm_3"];

	// Indicateurs globaux hebdomadaires
	float pertes_semaine <- 0.0;
	string saison_courante <- "recolte";
	float prix_ref_prod_annuel <- 195.0;
	float prix_ref_ouaga_annuel <- 255.0;
	float prix_ref_bobo_annuel <- 238.0;

	// Géométrie du monde (espace stylisé 100 x 100)
	geometry shape <- envelope(100 #m);

	init {
		seed <- float(graine);
		if (sonagess_on = 1) {
			actif_sonagess <- true;
		}

		do charger_table_llm;

		// Création des 3 marchés (graphe en étoile autour de Boucle du Mouhoun)
		create marche number: 1 {
			nom <- "Boucle du Mouhoun";
			est_production <- true;
			location <- {20, 50};
			prix_courant <- 195.0;
			prix_initial <- 195.0;
			dist_prod_km <- 0.0;
			m_prod <- self;
			historique_prix <- list_with(6, prix_courant);
		}

		create marche number: 1 {
			nom <- "Ouagadougou";
			est_production <- false;
			location <- {82, 74};
			prix_courant <- 255.0;
			prix_initial <- 255.0;
			dist_prod_km <- 230.0;
			m_ouaga <- self;
			historique_prix <- list_with(6, prix_courant);
		}

		create marche number: 1 {
			nom <- "Bobo-Dioulasso";
			est_production <- false;
			location <- {64, 18};
			prix_courant <- 238.0;
			prix_initial <- 238.0;
			dist_prod_km <- 180.0;
			m_bobo <- self;
			historique_prix <- list_with(6, prix_courant);
		}

		// Arêtes routières reliant la zone de production aux pôles urbains
		create route number: 1 {
			origine <- m_prod;
			destination <- m_ouaga;
			distance_km <- 230.0;
			shape <- line([m_prod.location, m_ouaga.location]);
		}

		create route number: 1 {
			origine <- m_prod;
			destination <- m_bobo;
			distance_km <- 180.0;
			shape <- line([m_prod.location, m_bobo.location]);
		}

		// Création des producteurs (zone de production)
		int idx_p <- 0;
		create producteur number: nb_producteurs {
			id_agent <- idx_p;
			idx_p <- idx_p + 1;
			do initialiser;
		}

		// Création des acheteurs (urbains et locaux)
		create acheteur number: nb_acheteurs_ville {
			marche_ref <- m_ouaga;
			demande_hebdo <- 190.0;
			budget_semaine <- 70000.0;
			stock <- demande_hebdo * 1.5;
			location <- m_ouaga.location + {rnd(-6.0, 6.0), rnd(-6.0, 6.0)};
		}

		create acheteur number: nb_acheteurs_ville {
			marche_ref <- m_bobo;
			demande_hebdo <- 165.0;
			budget_semaine <- 60000.0;
			stock <- demande_hebdo * 1.5;
			location <- m_bobo.location + {rnd(-6.0, 6.0), rnd(-6.0, 6.0)};
		}

		create acheteur number: nb_acheteurs_locaux {
			marche_ref <- m_prod;
			demande_hebdo <- 120.0;
			budget_semaine <- 38000.0;
			stock <- demande_hebdo * 1.5;
			location <- m_prod.location + {rnd(-6.0, 6.0), rnd(-6.0, 6.0)};
		}

		// Création des traders (répartis entre Ouagadougou et Bobo-Dioulasso)
		int nb_ia <- int(round(part_ia * nb_traders));
		int idx_t <- 0;
		create trader number: nb_traders {
			id_agent <- idx_t;
			marche_dest <- (idx_t mod 2 = 0) ? m_ouaga : m_bobo;
			tresorerie <- 2200000.0;
			tresorerie_initiale <- 2200000.0;
			ia <- (idx_t < nb_ia);
			delai_info <- ia ? 0 : 4;
			if (!ia) {
				profil_llm <- "trad";
			} else if (mode_ia = "regle") {
				profil_llm <- "regle";
			} else if (mode_ia = "heterogene") {
				profil_llm <- profils_heterogenes[idx_t mod length(profils_heterogenes)];
			} else {
				profil_llm <- mode_ia;
			}

			hist_dest <- list_with(6, marche_dest.prix_courant);
			location <- m_prod.location + {rnd(-4.0, 4.0), rnd(-4.0, 4.0)};
			idx_t <- idx_t + 1;
		}

		// Création du régulateur public SONAGESS (actif si S4)
		create regulateur_sonagess number: 1 {
			reg_sonagess <- self;
			stock <- actif_sonagess ? stock_sonagess_annuel : 0.0;
			location <- {50, 88};
		} }

	action charger_table_llm {
		string chemin <- "../includes/table_decisions_llm.csv";
		if (file_exists(chemin)) {
			file f <- csv_file(chemin, ",", true);
			matrix data <- matrix(f);
			loop r from: 0 to: data.rows - 1 {
				string prof <- string(data[0, r]);
				string p_rel <- string(data[1, r]);
				string tend <- string(data[2, r]);
				string stk <- string(data[3, r]);
				string sais <- string(data[4, r]);
				string cle <- prof + "_" + p_rel + "_" + tend + "_" + stk + "_" + sais;
				llm_marge[cle] <- float(data[5, r]);
				llm_frac_cap[cle] <- float(data[6, r]);
				llm_destock[cle] <- float(data[7, r]);
			}

		}

	}

	string determiner_saison (int sem_an) {
		if (sem_an < duree_recolte) {
			return "recolte";
		} else if (sem_an < 34) {
			return "post_recolte";
		} else {
			return "soudure";
		}

	}

	reflex semaine when: (cycle < duree_sim) {
		int sem_an <- cycle mod 52;
		saison_courante <- determiner_saison(sem_an);
		bool recolte <- (sem_an < duree_recolte);
		pertes_semaine <- 0.0;

		// 1. Récolte hebdomadaire et reconstitution éventuelle du stock SONAGESS en début de campagne
		if (recolte) {
			ask shuffle(producteur) {
				do recolter;
			}

		}

		if (actif_sonagess and sem_an = 0 and cycle > 0) {
			ask reg_sonagess {
				stock <- stock_sonagess_annuel;
			}

		}

		// 2. Préparation des offres amont (producteurs) et demandes amont (traders + acheteurs locaux)
		ask shuffle(producteur) {
			do decider_vente;
		}

		ask shuffle(trader) {
			do decider_achat_amont;
		}

		ask shuffle(acheteur where (each.marche_ref = m_prod)) {
			do decider_achat;
		}

		// 3. Compensation sur le marché de production (Boucle du Mouhoun)
		list<acteur> demandeurs_prod <- list<acteur>(trader) + list<acteur>(acheteur where (each.marche_ref = m_prod));
		ask m_prod {
			do compenser vendeurs: list<acteur>(producteur) demandeurs: demandeurs_prod;
		}

		// 4. Mise à jour des flux routiers et déplacement visuel des traders vers les villes
		ask route {
			flux_semaine <- 0.0;
		}

		ask shuffle(trader) {
			do decider_vente_aval;
			route r <- first(route where (each.destination = marche_dest));
			if (r != nil) {
				r.flux_semaine <- r.flux_semaine + qte_offre;
			}

			do goto target: marche_dest.location speed: 20.0;
		}

		// 5. Demandes des acheteurs urbains et intervention éventuelle de SONAGESS (S4)
		ask shuffle(acheteur where (each.marche_ref != m_prod)) {
			do decider_achat;
		}

		if (actif_sonagess) {
			ask reg_sonagess {
				do intervenir;
			}

		}

		// 6. Compensation sur les marchés de destination (Ouagadougou puis Bobo-Dioulasso)
		ask m_ouaga {
			list<acteur> vendeurs_ouaga <- list<acteur>(trader where (each.marche_dest = m_ouaga));
			if (actif_sonagess and reg_sonagess.offre_ouaga > 0.0) {
				vendeurs_ouaga <- vendeurs_ouaga + [reg_sonagess];
			}

			do compenser vendeurs: vendeurs_ouaga demandeurs: list<acteur>(acheteur where (each.marche_ref = m_ouaga));
		}

		ask m_bobo {
			list<acteur> vendeurs_bobo <- list<acteur>(trader where (each.marche_dest = m_bobo));
			if (actif_sonagess and reg_sonagess.offre_bobo > 0.0) {
				vendeurs_bobo <- vendeurs_bobo + [reg_sonagess];
			}

			do compenser vendeurs: vendeurs_bobo demandeurs: list<acteur>(acheteur where (each.marche_ref = m_bobo));
		}

		// 7. Mises à jour post-marché : conservation (pertes), consommation, apprentissage, historiques
		ask producteur {
			do conserver;
		}

		ask trader {
			do conserver;
		}

		ask producteur {
			do apprendre;
		}

		ask acheteur {
			do consommer;
		}

		ask marche {
			historique_prix <- historique_prix + prix_courant;
		}

		ask trader {
			hist_dest <- hist_dest + marche_dest.prix_courant;
			if (qte_offre > 1.0 and volume_vendu_semaine < 0.01) {
				invendu_consecutif <- invendu_consecutif + 1;
			} else {
				invendu_consecutif <- 0;
			}

			do goto target: m_prod.location speed: 20.0;
		}

		// Moyennes glissantes annuelles pour référence dynamique des agents
		prix_ref_prod_annuel <- mean(last(52, m_prod.historique_prix));
		prix_ref_ouaga_annuel <- mean(last(52, m_ouaga.historique_prix));
		prix_ref_bobo_annuel <- mean(last(52, m_bobo.historique_prix));

		// 8. Export des données de simulation
		if (activer_sorties) {
			do enregistrer_sorties;
		}

	}

	action enregistrer_sorties {
		string
		tag_run <- scenario_nom + "_ia" + int(round(part_ia * 100)) + "_" + mode_ia + "_cr" + int(round(-choc_rendement * 100)) + "_ct" + int(round(choc_transport * 100)) + "_s" + graine;
		// Les parametres de sensibilite doivent apparaitre dans le nom de sortie :
		// sinon les 27 combinaisons ecrasent leurs fichiers entre elles par graine.
		if (scenario_nom = "OAT_sens") {
			tag_run <- tag_run + "_cout" + int(round(cout_transport_km * 1000)) + "_info" + int(round(part_informes * 100)) + "_perte" + int(round(perte_stockage * 10000));
		}

		string f_hebdo <- dossier_sortie + "hebdo_" + tag_run + ".csv";
		list<trader> t_ia <- trader where (each.ia);
		list<trader> t_trad <- trader where (!each.ia);
		float prof_ia <- empty(t_ia) ? 0.0 : mean(t_ia collect each.profit_net());
		float prof_trad <- empty(t_trad) ? 0.0 : mean(t_trad collect each.profit_net());
		float stk_prod <- sum(producteur collect each.stock);
		float stk_trad <- sum(trader collect each.stock);
		bool rw <- (cycle = 0);
		save
		[scenario_nom, part_ia, mode_ia, choc_rendement, choc_transport, actif_sonagess, graine, cycle, saison_courante, round(m_prod.prix_courant * 100) / 100, round(m_bobo.prix_courant * 100) / 100, round(m_ouaga.prix_courant * 100) / 100, round(m_prod.volume_semaine * 10) / 10, round(m_bobo.volume_semaine * 10) / 10, round(m_ouaga.volume_semaine * 10) / 10, round(stk_prod * 10) / 10, round(stk_trad * 10) / 10, round(pertes_semaine * 10) / 10, round(prof_ia), round(prof_trad)]
		to: f_hebdo format: "csv" rewrite: rw;
		if (cycle = duree_sim - 1) {
			string f_prod <- dossier_sortie + "prod_" + tag_run + ".csv";
			string f_trad <- dossier_sortie + "traders_" + tag_run + ".csv";
			bool first_p <- true;
			ask producteur {
				float p_moy <- (volume_vendu_total > 0.0) ? (revenu_cumule / volume_vendu_total) : 0.0;
				float part_rec <- (volume_vendu_total > 0.0) ? (volume_vendu_recolte / volume_vendu_total) : 0.0;
				save
				[scenario_nom, part_ia, mode_ia, choc_rendement, choc_transport, actif_sonagess, graine, id_agent, classe, informe, round(production_base), round(revenu_cumule), round(tresorerie), round(part_rec * 1000) / 1000, round(p_moy * 100) / 100, round(volume_vendu_total)]
				to: f_prod format: "csv" rewrite: first_p;
				first_p <- false;
			}

			bool first_t <- true;
			ask trader {
				save
				[scenario_nom, part_ia, mode_ia, choc_rendement, choc_transport, actif_sonagess, graine, id_agent, ia, profil_llm, marche_dest.nom, round(tresorerie), round(stock), round(profit_net()), round(volume_achete_total), round(volume_vendu_total)]
				to: f_trad format: "csv" rewrite: first_t;
				first_t <- false;
			}

		}

	} }

	// --- Entités spatiales : Marchés et Routes ---
species marche {
	string nom;
	bool est_production <- false;
	float prix_courant <- 195.0;
	float prix_initial <- 195.0;
	float dist_prod_km <- 0.0;
	float volume_semaine <- 0.0;
	list<float> historique_prix <- [];

	action compenser (list<acteur> vendeurs, list<acteur> demandeurs) {
		list<acteur> v <- (vendeurs where (each.qte_offre > 0.001)) sort_by (each.prix_offre);
		list<acteur> a <- (demandeurs where (each.qte_demande > 0.001)) sort_by (-each.prix_demande);
		float offre_tot <- sum(v collect each.qte_offre);
		float demande_tot <- sum(a collect each.qte_demande);
		int i <- 0;
		int j <- 0;
		float vol <- 0.0;
		float val <- 0.0;
		loop while: (i < length(v) and j < length(a)) {
			acteur s <- v[i];
			acteur b <- a[j];
			if (b.prix_demande < s.prix_offre) {
				break;
			}

			float q <- min([s.qte_offre, b.qte_demande]);
			float p <- (s.prix_offre + b.prix_demande) / 2.0;
			ask s {
				do vendre quantite: q prix: p;
			}

			ask b {
				do acheter quantite: q prix: p;
			}

			vol <- vol + q;
			val <- val + q * p;
			if (s.qte_offre <= 0.001) {
				i <- i + 1;
			}

			if (b.qte_demande <= 0.001) {
				j <- j + 1;
			}

		}

		volume_semaine <- vol;
		if (vol > 0.0) {
			prix_courant <- val / vol;
		} else {
		// Tâtonnement modéré par déséquilibre si aucun appariement n'a eu lieu
			if (demande_tot > 10.0 and offre_tot < 10.0) {
				prix_courant <- prix_courant * 1.015;
			} else if (offre_tot > 10.0 and demande_tot > 10.0) {
				if (demande_tot >= offre_tot) {
					prix_courant <- prix_courant * 1.01;
				} else {
					prix_courant <- prix_courant * 0.99;
				}

			} else if (offre_tot > 10.0 and demande_tot < 10.0) {
				prix_courant <- prix_courant * 0.985;
			} }

		prix_courant <- min([550.0, max([100.0, prix_courant])]);
	}

	aspect default {
		float rayon <- est_production ? 6.5 : 5.5;
		rgb col <- est_production ? #forestgreen : (nom = "Ouagadougou" ? #crimson : #royalblue);
		draw circle(rayon) color: col border: #black;
		draw nom + "\n" + string(round(prix_courant)) + " F" at: location + {-10, -rayon - 3} color: #black font: font("SansSerif", 10, #bold);
	} }

species route {
	marche origine;
	marche destination;
	float distance_km;
	float flux_semaine <- 0.0;

	aspect default {
		float epaisseur <- 0.5 + min([3.5, flux_semaine / 1500.0]);
		rgb col <- (choc_transport > 0.0) ? #orange : #slategray;
		draw shape + epaisseur color: col;
		point mid <- (origine.location + destination.location) / 2.0;
		draw string(int(distance_km)) + " km (" + int(round(flux_semaine)) + " kg)" at: mid color: #dimgray font: font("SansSerif", 8, #plain);
	}

}

// --- Classe mère abstraite : Acteur du marché ---
species acteur {
	int id_agent <- 0;
	float stock <- 0.0;
	float tresorerie <- 0.0;
	float revenu_cumule <- 0.0;
	float cout_total_achats <- 0.0;
	float volume_vendu_total <- 0.0;
	float volume_achete_total <- 0.0;
	float qte_offre <- 0.0;
	float prix_offre <- 0.0;
	float qte_demande <- 0.0;
	float prix_demande <- 0.0;
	float taux_perte_specifique <- perte_stockage;

	action reset_ordres {
		qte_offre <- 0.0;
		qte_demande <- 0.0;
	}

	action _vendre (float quantite, float prix) {
		stock <- max([0.0, stock - quantite]);
		qte_offre <- max([0.0, qte_offre - quantite]);
		tresorerie <- tresorerie + quantite * prix;
		revenu_cumule <- revenu_cumule + quantite * prix;
		volume_vendu_total <- volume_vendu_total + quantite;
	}

	action vendre (float quantite, float prix) {
		do _vendre quantite: quantite prix: prix;
	}

	action _acheter (float quantite, float prix) {
		stock <- stock + quantite;
		qte_demande <- max([0.0, qte_demande - quantite]);
		tresorerie <- tresorerie - quantite * prix;
		cout_total_achats <- cout_total_achats + quantite * prix;
		volume_achete_total <- volume_achete_total + quantite;
	}

	action acheter (float quantite, float prix) {
		do _acheter quantite: quantite prix: prix;
	}

	action conserver {
		float perte <- stock * taux_perte_specifique;
		stock <- stock - perte;
		pertes_semaine <- pertes_semaine + perte;
	}

}

// --- Producteurs agricoles ---
species producteur parent: acteur {
	string classe;
	float production_base;
	float besoin_cash;
	bool informe;
	float cout_prod <- 120.0;
	float dernier_prix_recu <- 195.0;
	float volume_vendu_recolte <- 0.0;

	action initialiser {
		taux_perte_specifique <- perte_stockage;
		float u <- rnd(1.0);
		if (u < 0.50) {
			classe <- "pauvre";
			production_base <- gauss(1800.0, 350.0);
			besoin_cash <- 6000.0;
		} else if (u < 0.85) {
			classe <- "moyen";
			production_base <- gauss(3800.0, 700.0);
			besoin_cash <- 11000.0;
		} else {
			classe <- "aise";
			production_base <- gauss(8500.0, 1300.0);
			besoin_cash <- 18000.0;
		}

		production_base <- max([400.0, production_base]);
		stock <- production_base * 0.12; // stock de report initial de fin de campagne précédente
		informe <- flip(part_informes);
		tresorerie <- 2.0 * besoin_cash;
		location <- m_prod.location + {rnd(-11.0, 11.0), rnd(-11.0, 11.0)};
	}

	action recolter {
		stock <- stock + production_base * (1.0 + choc_rendement) / duree_recolte;
	}

	action decider_vente {
		do reset_ordres;
		tresorerie <- tresorerie - besoin_cash;
		if (stock <= 0.1) {
			return;
		}

		float cout_tr_ouaga <- cout_transport_km * (1.0 + choc_transport) * m_ouaga.dist_prod_km;
		float cout_tr_bobo <- cout_transport_km * (1.0 + choc_transport) * m_bobo.dist_prod_km;
		float ref <- dernier_prix_recu;
		if (informe) {
			float parite_ville <- max([m_ouaga.prix_courant - cout_tr_ouaga, m_bobo.prix_courant - cout_tr_bobo]);
			// Un producteur informé combine prix local et parité nette des villes (sans se couper du marché)
			ref <- 0.55 * dernier_prix_recu + 0.45 * max([dernier_prix_recu, parite_ville * 0.92]);
		}

		// Pression saisonnière : récolte abondante (creux fin récolte/janvier), puis hausse continue jusqu'en soudure
		int sem_an <- cycle mod 52;
		float facteur_saison <- (sem_an < 16) ? (0.95 - 0.05 * (sem_an / 15.0)) : (0.90 + 0.16 * ((sem_an - 16) / 35.0));
		float urgence <- (tresorerie < 0.0) ? min([0.28, -tresorerie / (4.0 * besoin_cash)]) : 0.0;
		prix_offre <- max([1.10 * cout_prod, ref * facteur_saison * (1.0 - urgence)]);
		float forcee <- (tresorerie < 0.0) ? (-tresorerie / prix_offre) : 0.0;
		// Taux d'écoulement saisonnier : ventes abondantes jusqu'en janvier, rétention en post-récolte, déstockage en soudure
		float taux_base <- (sem_an < 16) ? 0.055 : ((sem_an < 34) ? 0.022 : 0.042);
		if (classe = "aise") {
			taux_base <- taux_base * 0.70;
		} else if (classe = "pauvre") {
			taux_base <- taux_base * 1.25;
		}

		if (sem_an < 16 and (classe = "aise" or informe)) {
			taux_base <- taux_base * 0.65;
		} else if (saison_courante = "soudure" and (classe = "aise" or informe)) {
			taux_base <- taux_base * 1.45;
		}

		float volontaire <- stock * taux_base;
		qte_offre <- min([stock, forcee + volontaire]);
	}

	action vendre (float quantite, float prix) {
		do _vendre quantite: quantite prix: prix;
		if (saison_courante = "recolte") {
			volume_vendu_recolte <- volume_vendu_recolte + quantite;
		}

	}

	action apprendre {
		dernier_prix_recu <- m_prod.prix_courant;
	}

	aspect default {
		rgb col <- (classe = "pauvre") ? #sandybrown : ((classe = "moyen") ? #gold : #darkgreen);
		draw circle(1.1) color: col border: (informe ? #blue : #black);
	}

}

// --- Acheteurs locaux et urbains ---
species acheteur parent: acteur {
	marche marche_ref;
	float demande_hebdo <- 180.0;
	float budget_semaine <- 70000.0;
	float taux_perte_specifique <- 0.0;

	action decider_achat {
		do reset_ordres;
		tresorerie <- budget_semaine;
		float cible <- 2.0 * demande_hebdo;
		float manque <- max([0.0, cible - stock]);
		if (manque <= 0.01) {
			return;
		}

		float prime_penurie <- 0.14 * (manque / cible);
		prix_demande <- min([320.0, marche_ref.prix_courant * (1.0 + prime_penurie)]);
		qte_demande <- min([manque, tresorerie / prix_demande]);
	}

	action acheter (float quantite, float prix) {
		do _acheter quantite: quantite prix: prix;
	}

	action consommer {
		stock <- max([0.0, stock - demande_hebdo]);
	}

	aspect default {
		draw square(1.4) color: #steelblue border: #black;
	}

}

// --- Traders / Négociants (Traditionnels, IA à règles, IA LLM) ---
species trader parent: acteur skills: [moving] {
	bool ia <- false;
	string profil_llm <- "trad";
	marche marche_dest;
	float tresorerie_initiale <- 2200000.0;
	float marge_cible <- 0.08;
	float fraction_capital <- 0.70;
	float taux_destockage <- 0.90;
	int delai_info <- 4;
	list<float> hist_dest <- [];
	float cout_moyen_stock <- 195.0;
	float volume_vendu_semaine <- 0.0;
	int invendu_consecutif <- 0;
	float capacite_stock_ref <- 10000.0;
	float prix_dest_percu {
		int n <- length(hist_dest);
		if (n = 0) {
			return marche_dest.prix_courant;
		}

		int idx <- max([0, n - 1 - delai_info]);
		return hist_dest[idx];
	}

	string tendance_percue {
		int n <- length(hist_dest);
		int idx_now <- max([0, n - 1 - delai_info]);
		int idx_prev <- max([0, idx_now - 4]);
		float p_now <- hist_dest[idx_now];
		float p_prev <- hist_dest[idx_prev];
		float var_rel <- (p_prev > 0.0) ? ((p_now - p_prev) / p_prev) : 0.0;
		if (var_rel < -0.03) {
			return "baisse";
		} else if (var_rel > 0.03) {
			return "hausse";
		} else {
			return "stable";
		}

	}

	string etat_prix_discret {
		float p <- prix_dest_percu();
		float p_ref <- (marche_dest = m_ouaga) ? prix_ref_ouaga_annuel : prix_ref_bobo_annuel;
		float ratio <- (p_ref > 0.0) ? (p / p_ref) : 1.0;
		if (ratio < 0.93) {
			return "bas";
		} else if (ratio > 1.07) {
			return "haut";
		} else {
			return "normal";
		}

	}

	string etat_stock_discret {
		float ratio <- stock / capacite_stock_ref;
		if (ratio < 0.15) {
			return "vide";
		} else if (ratio > 0.55) {
			return "plein";
		} else {
			return "moyen";
		}

	}

	action mettre_a_jour_strategie {
		taux_perte_specifique <- perte_stockage * 0.5;
		if (!ia) {
		// Trader traditionnel : prime de risque liée au retard d'information (marge 9%)
			marge_cible <- 0.09;
			fraction_capital <- 0.65;
			taux_destockage <- 0.85;
		} else if (profil_llm = "regle") {
		// Trader IA à règles : information immédiate -> marge plus compétitive (5% à 7%)
			string ep <- etat_prix_discret();
			marge_cible <- (saison_courante = "soudure") ? 0.07 : 0.05;
			fraction_capital <- (saison_courante = "recolte" or ep = "bas") ? 0.78 : 0.55;
			taux_destockage <- (saison_courante = "recolte" and ep = "bas") ? 0.55 : 0.92;
		} else {
			string cle <- profil_llm + "_" + etat_prix_discret() + "_" + tendance_percue() + "_" + etat_stock_discret() + "_" + saison_courante;
			if (llm_marge contains_key cle) {
				marge_cible <- llm_marge[cle];
				fraction_capital <- llm_frac_cap[cle];
				taux_destockage <- llm_destock[cle];
			} else {
				marge_cible <- 0.08;
				fraction_capital <- 0.70;
				taux_destockage <- 0.85;
			}

		}

	}

	action decider_achat_amont {
		do reset_ordres;
		do mettre_a_jour_strategie;
		float cout_tr <- cout_transport_km * (1.0 + choc_transport) * marche_dest.dist_prod_km;
		prix_demande <- prix_dest_percu() * (1.0 - marge_cible) - cout_tr;
		if (prix_demande <= 0.0 or tresorerie <= 1000.0) {
			qte_demande <- 0.0;
			return;
		}

		float cap_engage <- max([0.0, tresorerie]) * fraction_capital;
		qte_demande <- cap_engage / prix_demande;
	}

	action acheter (float quantite, float prix) {
		float cout_tr <- cout_transport_km * (1.0 + choc_transport) * marche_dest.dist_prod_km;
		float cout_rendu <- prix + cout_tr;
		float stock_avant <- stock;
		do _acheter quantite: quantite prix: cout_rendu;
		if (stock > 0.0) {
			cout_moyen_stock <- (stock_avant * cout_moyen_stock + quantite * cout_rendu) / stock;
		}

	}

	action decider_vente_aval {
		do reset_ordres;
		volume_vendu_semaine <- 0.0;
		if (stock <= 0.1) {
			return;
		}

		float cible_cout <- cout_moyen_stock * (1.0 + marge_cible);
		float cible_marche <- prix_dest_percu() * (1.0 + 0.35 * marge_cible);
		float decote <- min([0.22, 0.04 * invendu_consecutif]);
		prix_offre <- max([cout_moyen_stock * (0.96 - decote * 0.5), min([cible_cout, cible_marche]) * (1.0 - decote)]);
		qte_offre <- stock * taux_destockage;
	}

	action vendre (float quantite, float prix) {
		do _vendre quantite: quantite prix: prix;
		volume_vendu_semaine <- volume_vendu_semaine + quantite;
	}

	float profit_net {
		float valeur_stock <- stock * cout_moyen_stock;
		return (tresorerie + valeur_stock) - tresorerie_initiale;
	}

	aspect default {
		rgb col <- !ia ? #gray : (profil_llm = "regle" ? #dodgerblue : #darkviolet);
		draw triangle(2.6) color: col border: #black;
	}

}

// --- Scénario S4 : Régulateur public SONAGESS (ventes à prix social en soudure) ---
species regulateur_sonagess parent: acteur {
	float offre_ouaga <- 0.0;
	float offre_bobo <- 0.0;
	float taux_perte_specifique <- 0.0;

	action intervenir {
		do reset_ordres;
		offre_ouaga <- 0.0;
		offre_bobo <- 0.0;
		if (!actif_sonagess or stock <= 1.0) {
			return;
		}

		if (saison_courante = "soudure" or m_ouaga.prix_courant > 255.0 or m_bobo.prix_courant > 245.0) {
			float q_tot <- min([stock, 2200.0]);
			offre_ouaga <- q_tot * 0.55;
			offre_bobo <- q_tot * 0.45;
			qte_offre <- q_tot;
			prix_offre <- prix_social_sonagess;
		}

	}

	aspect default {
		if (actif_sonagess) {
			draw hexagon(3.2) color: #teal border: #black;
			draw "SONAGESS (" + int(round(stock)) + " kg)" at: location + {-14, -5} color: #teal font: font("SansSerif", 9, #bold);
		}

	}

}

// --- Expérience GUI interactive ---
experiment Principal type: gui {
	parameter "Part de traders IA" var: part_ia min: 0.0 max: 1.0 step: 0.1;
	parameter "Mode des traders IA" var: mode_ia among: ["regle", "ensemble", "heterogene", "llm_1", "llm_2", "llm_3"];
	parameter "Part producteurs informés" var: part_informes min: 0.0 max: 1.0 step: 0.1;
	parameter "Coût transport (FCFA/kg/km)" var: cout_transport_km min: 0.04 max: 0.35 step: 0.02;
	parameter "Choc rendement" var: choc_rendement min: -0.5 max: 0.2 step: 0.05;
	parameter "Choc coût transport" var: choc_transport min: 0.0 max: 1.0 step: 0.1;
	parameter "Activer stock public SONAGESS" var: actif_sonagess;
	output {
		layout #split;
		display Reseau_Marches type: 2d {
			species route aspect: default;
			species marche aspect: default;
			species producteur aspect: default;
			species acheteur aspect: default;
			species trader aspect: default;
			species regulateur_sonagess aspect: default;
		}

		display Dynamique_Prix {
			chart "Prix hebdomadaires du maïs blanc (FCFA/kg)" type: series {
				data "Production (Boucle du Mouhoun)" value: m_prod.prix_courant color: #forestgreen;
				data "Bobo-Dioulasso" value: m_bobo.prix_courant color: #royalblue;
				data "Ouagadougou" value: m_ouaga.prix_courant color: #crimson;
			}

		}

		display Stocks_Et_Volumes {
			chart "Volumes échangés par semaine (kg)" type: series {
				data "Vol. Production" value: m_prod.volume_semaine color: #forestgreen;
				data "Vol. Ouagadougou" value: m_ouaga.volume_semaine color: #crimson;
				data "Vol. Bobo" value: m_bobo.volume_semaine color: #royalblue;
			}

		}

		display Revenus_Producteurs {
			chart "Revenu cumulé moyen selon l'accès à l'information (FCFA)" type: series {
				data "Producteurs informés" value: mean((producteur where each.informe) collect each.revenu_cumule) color: #blue;
				data "Producteurs non informés" value: mean((producteur where (!each.informe)) collect each.revenu_cumule) color: #orange;
			}

		}

		monitor "Saison courante" value: saison_courante;
		monitor "Écart Ouaga - Production (FCFA/kg)" value: round((m_ouaga.prix_courant - m_prod.prix_courant) * 10) / 10;
		monitor "Écart Bobo - Production (FCFA/kg)" value: round((m_bobo.prix_courant - m_prod.prix_courant) * 10) / 10;
		monitor "Stock total producteurs (kg)" value: round(sum(producteur collect each.stock));
		monitor "Stock total traders (kg)" value: round(sum(trader collect each.stock));
	}

}

// --- Expérience Batch Test rapide (validation calibration) ---
experiment Batch_TestCalib type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103];
	parameter "part_ia" var: part_ia among: [0.0, 0.3];
	parameter "mode_ia" var: mode_ia among: ["regle"];
	parameter "scenario_nom" var: scenario_nom among: ["TestCalib"];
}

// --- Expérience Batch 1 : Validation S0 (0% IA) et S1 (IA à règles) ---
experiment Batch_S0_S1 type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120];
	parameter "part_ia" var: part_ia among: [0.0, 0.1, 0.3, 0.5];
	parameter "mode_ia" var: mode_ia among: ["regle"];
	parameter "scenario_nom" var: scenario_nom among: ["S0_S1_regle"];
}

// --- Expérience Batch 2 : Scénario S2 Multi-LLM (Ensemble vs Hétérogène vs Mono-LLM) ---
experiment Batch_S2_LLM type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120];
	parameter "part_ia" var: part_ia among: [0.1, 0.3, 0.5];
	parameter "mode_ia" var: mode_ia among: ["ensemble", "heterogene", "llm_1", "llm_2", "llm_3"];
	parameter "scenario_nom" var: scenario_nom among: ["S2_llm"];
}

// --- Expérience Batch 3 : Scénarios de choc S3 (rendement -30% et choc mixte transport +50%) ---
experiment Batch_S3_Choc type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120];
	parameter "part_ia" var: part_ia among: [0.0, 0.3, 0.5];
	parameter "mode_ia" var: mode_ia among: ["regle", "ensemble"];
	parameter "choc_rendement" var: choc_rendement among: [-0.30];
	parameter "choc_transport" var: choc_transport among: [0.0, 0.50];
	parameter "scenario_nom" var: scenario_nom among: ["S3_choc"];
}

// --- Expérience Batch 4 : Scénario S4 régulation publique SONAGESS ---
experiment Batch_S4_SONAGESS type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120];
	parameter "part_ia" var: part_ia among: [0.0, 0.3, 0.5];
	parameter "mode_ia" var: mode_ia among: ["regle", "ensemble"];
	parameter "choc_rendement" var: choc_rendement among: [-0.30];
	parameter "sonagess_on" var: sonagess_on among: [1];
	parameter "scenario_nom" var: scenario_nom among: ["S4_sonagess"];
}

// --- Expérience Batch 5 : Analyse factorielle de sensibilité (+/- 20%) ---
experiment Batch_Sensibilite type: batch repeat: 1 keep_seed: true until: (cycle >= duree_sim) {
	parameter "graine" var: graine among: [101, 102, 103, 104, 105, 106, 107, 108, 109, 110];
	parameter "part_ia" var: part_ia among: [0.3];
	parameter "mode_ia" var: mode_ia among: ["regle"];
	parameter "cout_transport_km" var: cout_transport_km among: [0.112, 0.14, 0.168];
	parameter "part_informes" var: part_informes among: [0.24, 0.30, 0.36];
	parameter "perte_stockage" var: perte_stockage among: [0.0024, 0.003, 0.0036];
	parameter "scenario_nom" var: scenario_nom among: ["OAT_sens"];
}
