extends Node3D

# --- 1. CONFIGURATION & CONSTANTES ---
const DUREE_HIGHLIGHT: float = 0.8
const DUREE_INTERVALLE: float = 0.6
const NOMBRE_BOUTONS_SEQUENCE: int = 7

# Codes des Conditions
enum Condition {
	XR_BASE,
	NEUTRE,
	NEG_SILENCE,
	NEG_CLIGNO,
	NEG_SONS_SOCIAUX,
	NEG_BEBE_CLIGNO
}

# Couleurs
const COLOR_OFF: Color = Color.DARK_GRAY 
const COLOR_HIGHLIGHT: Color = Color(0.2, 1.0, 0.2) # Vert
const COLOR_ERROR: Color = Color.RED

# --- 2. REFERENCES ---
@onready var Liste_Buttons: Array[StaticBody3D] = [
	$InteractiveButton1, $InteractiveButton2, $InteractiveButton3,
	$InteractiveButton4, $InteractiveButton5, $InteractiveButton6,
	$InteractiveButton7, $InteractiveButton8, $InteractiveButton9
]

@onready var ready_button: StaticBody3D = $Ready/ReadyButton
@onready var ready_node: Node3D = $Ready
@onready var indication: Label3D = $Indication

# Environnements
@onready var Liste_env : Array[Node3D] = [
	$XR,             # 0
	$salle_neutre,   # 1
	$salle_negative  # 2
] 

@onready var world_environment: WorldEnvironment = $"../WorldEnvironment"
@onready var spot_light_3d: SpotLight3D = $SpotLight3D

# Audio & Ressources
const WHITENOISE = preload("uid://tg27k2emifsd")
const LIGHT_BULB = preload("uid://tcf8tn3xr2ny")

const BABY_CRYING = preload("uid://cmq6wpj8ly5nf")
const BABY_SLAP = preload("uid://nxnjvhrqux4n")

const BREATHING = preload("uid://ehstu0px03d1")
const DOOR_KNOCKING = preload("uid://b8gp20p5fywg7")
const FOOTSTEPS = preload("uid://dxdanoajtp5gj")
const HEARTBEAT_120_BPM = preload("uid://bvitdeebqavt1")

# Liste des sons "sociaux" pour le tirage aléatoire
var sons_sociaux_list = [BREATHING, DOOR_KNOCKING, FOOTSTEPS]

@onready var liste_audio_streamer : Array[AudioStreamPlayer3D] = [
	$PlacementAudio/SolAvant, $PlacementAudio/SolArriere,
	$PlacementAudio/SolGauche, $PlacementAudio/SolDroite,
	$PlacementAudio/MilieuAvant, $PlacementAudio/MilieuArriere,
	$PlacementAudio/MilieuGauche, $PlacementAudio/MilieuDroite
]
@onready var son_env: AudioStreamPlayer3D = $PlacementAudio/SonEnv

# --- 3. VARIABLES D'ETAT DE L'EXPERIENCE ---
var file_path: String = "user://resultats_methodo.csv"
var liste_essais: Array[Dictionary] = []
var current_trial_index: int = -1        
var is_experiment_started: bool = false
var condition_actuelle_appliquee: int = -1 # Pour éviter de recharger l'ambiance inutilement

# Etat Ambiance
var flicker_active: bool = false
var ambiance_sonore_active: bool = false

# Variables de la tâche en cours
var sequence_cible: Array[StaticBody3D] = []
var index_reponse_attendu: int = 0
var t0_debut_reponse: int = 0            
var input_locked: bool = true            

# --- 4. INITIALISATION (_ready) ---
func _ready() -> void:
	# --- DEMANDE DE PERMISSIONS ANDROID ---
	if OS.get_name() == "Android":
		OS.request_permissions()
	
	randomize()
	_preparer_fichier_csv()
	_generer_protocole_complet()
	
	# Connexions
	if ready_button.has_signal("interacted"):
		ready_button.connect("interacted", _on_ready_pressed_signal)
	
	for btn in Liste_Buttons:
		if btn.has_signal("interacted"):
			btn.connect("interacted", _on_button_input)
			
	# Masquer les env au départ sauf XR ?
	_reset_ambiance()
	Liste_env[0].show() # XR Base par défaut

# --- 5. CONSTRUCTION DU PROTOCOLE ---
func _generer_protocole_complet() -> void:
	liste_essais.clear()
	
	# Bloc 1 : XR_BASE (4 essais)
	for i in range(4):
		liste_essais.append({"id": i, "condition": Condition.XR_BASE, "bloc": 1})
		
	# Bloc 2 : NEUTRE (4 essais)
	for i in range(4):
		liste_essais.append({"id": i+4, "condition": Condition.NEUTRE, "bloc": 2})
		
	# Bloc 3 : NEGATIF (8 essais)
	var start_id = 8
	# 2x Silence
	liste_essais.append({"id": start_id,   "condition": Condition.NEG_SILENCE, "bloc": 3})
	liste_essais.append({"id": start_id+1, "condition": Condition.NEG_SILENCE, "bloc": 3})
	# 2x Cligno
	liste_essais.append({"id": start_id+2, "condition": Condition.NEG_CLIGNO, "bloc": 3})
	liste_essais.append({"id": start_id+3, "condition": Condition.NEG_CLIGNO, "bloc": 3})
	# 2x Sons Sociaux
	liste_essais.append({"id": start_id+4, "condition": Condition.NEG_SONS_SOCIAUX, "bloc": 3})
	liste_essais.append({"id": start_id+5, "condition": Condition.NEG_SONS_SOCIAUX, "bloc": 3})
	# 2x Bebe + Cligno
	liste_essais.append({"id": start_id+6, "condition": Condition.NEG_BEBE_CLIGNO, "bloc": 3})
	liste_essais.append({"id": start_id+7, "condition": Condition.NEG_BEBE_CLIGNO, "bloc": 3})
	
	print("Protocole généré : ", liste_essais.size(), " essais prévus.")

# --- 6. PROCESSUS DE JEU ---

func _on_ready_pressed_signal(_btn_ref) -> void:
	_on_ready_pressed_logic()

func _on_ready_pressed_logic() -> void:
	# Cette fonction est appelée au tout début ET entre chaque bloc
	if not is_experiment_started:
		print("Bouton Ready activé ! Lancement...")
		
		# Désactivation visuelle et interaction du Ready
		ready_button.can_interact = false
		if ready_button.get_node_or_null("CollisionShape3D"):
			ready_button.get_node("CollisionShape3D").disabled = true
		ready_node.hide()
		
		is_experiment_started = true
		lancer_prochain_essai()

func lancer_prochain_essai() -> void:
	current_trial_index += 1
	
	if current_trial_index >= liste_essais.size():
		fin_experience()
		return
		
	var trial_data = liste_essais[current_trial_index]
	print("\n--- Démarrage Essai #", trial_data.id, " | Condition: ", Condition.keys()[trial_data.condition], " ---")
	
	# 1. Mise en place de l'ambiance (Seulement si elle a changé)
	# Note : Si on vient d'une pause bloc, l'ambiance est DÉJÀ active (voir terminer_essai)
	if condition_actuelle_appliquee != trial_data.condition:
		appliquer_ambiance(trial_data.condition)
	
	# 2. Préparation
	input_locked = true
	indication.text = "Préparez-vous..."
	await get_tree().create_timer(1.0).timeout 
	
	# 3. Génération Séquence
	sequence_cible.clear()
	var pool_boutons = Liste_Buttons.duplicate()
	pool_boutons.shuffle() 
	sequence_cible = pool_boutons.slice(0, NOMBRE_BOUTONS_SEQUENCE)
	
	# 4. Présentation
	await presenter_sequence()
	
	# 5. Phase "A vous"
	indication.text = ">>> A VOUS ! <<<"
	t0_debut_reponse = Time.get_ticks_msec()
	index_reponse_attendu = 0
	input_locked = false

func presenter_sequence() -> void:
	for bouton in sequence_cible:
		changer_couleur_bouton(bouton, COLOR_HIGHLIGHT)
		await get_tree().create_timer(DUREE_HIGHLIGHT).timeout
		changer_couleur_bouton(bouton, COLOR_OFF)
		await get_tree().create_timer(DUREE_INTERVALLE).timeout

# --- 7. GESTION DES INPUTS ---

func _on_button_input(bouton_presse: StaticBody3D) -> void:
	if input_locked: return
	
	var bouton_attendu = sequence_cible[index_reponse_attendu]
	
	if bouton_presse == bouton_attendu:
		clignoter_feedback(bouton_presse, COLOR_HIGHLIGHT)
		index_reponse_attendu += 1
		if index_reponse_attendu >= sequence_cible.size():
			terminer_essai(true)
	else:
		clignoter_feedback(bouton_presse, COLOR_ERROR)
		terminer_essai(false)

func terminer_essai(succes: bool) -> void:
	input_locked = true
	var t_fin = Time.get_ticks_msec()
	var temps_total_sec = (t_fin - t0_debut_reponse) / 1000.0
	var score = 7 if succes else index_reponse_attendu
	
	indication.text = "Essai terminé. Score: " + str(score) + "/7"
	enregistrer_donnees_csv(succes, score, temps_total_sec)
	
	await get_tree().create_timer(2.0).timeout
	
	# --- LOGIQUE DE PAUSE ET TRANSITION ---
	var prochain_index = current_trial_index + 1
	
	if prochain_index < liste_essais.size():
		var bloc_actuel = liste_essais[current_trial_index].bloc
		var bloc_suivant = liste_essais[prochain_index].bloc
		
		if bloc_actuel != bloc_suivant:
			print("--- CHANGEMENT DE BLOC DETECTÉ ---")
			# ICI : On applique immédiatement la NOUVELLE ambiance pour le prochain bloc
			var prochaine_condition = liste_essais[prochain_index].condition
			appliquer_ambiance(prochaine_condition)
			
			_afficher_pause_bloc()
		else:
			lancer_prochain_essai()
	else:
		fin_experience()

func _afficher_pause_bloc() -> void:
	is_experiment_started = false 
	indication.text = "Nouvel environnement.\nAppuyez sur le bouton quand vous êtes prêt."
	ready_node.show()
	ready_button.can_interact = true
	if ready_button.get_node_or_null("CollisionShape3D"):
		ready_button.get_node("CollisionShape3D").disabled = false

# --- 8. AMBIANCE & LOGIQUE DYNAMIQUE ---

func _reset_ambiance() -> void:
	flicker_active = false
	ambiance_sonore_active = false
	condition_actuelle_appliquee = -1
	
	# Reset Lumière
	spot_light_3d.light_energy = 1.0 
	world_environment.environment.background_energy_multiplier = 1.0
	
	# Cacher les environnements
	for env in Liste_env:
		env.hide()
		
	# Stopper tous les sons
	for player in liste_audio_streamer:
		player.stop()

func appliquer_ambiance(cond_id: int) -> void:
	# Si on est déjà dans cette ambiance, on ne fait rien (pour éviter de couper les sons)
	if condition_actuelle_appliquee == cond_id:
		return
		
	# Sinon, on reset et on applique
	_reset_ambiance()
	condition_actuelle_appliquee = cond_id
	
	match cond_id:
		Condition.XR_BASE:
			Liste_env[0].show()
			
		Condition.NEUTRE:
			Liste_env[1].show()
			son_env.stream = WHITENOISE
			son_env.play()
			
		Condition.NEG_SILENCE:
			son_env.stop()
			Liste_env[2].show()
			world_environment.environment.background_energy_multiplier = 0.15
			spot_light_3d.light_energy = 0.3
			
		Condition.NEG_CLIGNO:
			Liste_env[2].show()
			world_environment.environment.background_energy_multiplier = 0.15
			flicker_active = true
			son_env.stream = LIGHT_BULB
			son_env.play()
			# Clignotement rapide et nerveux (défaut)
			_gerer_clignotement(0.05, 0.3) 
			
		Condition.NEG_SONS_SOCIAUX:
			son_env.stop()
			Liste_env[2].show()
			world_environment.environment.background_energy_multiplier = 0.15
			spot_light_3d.light_energy = 1.0
			
			_jouer_son_sur_random_player(HEARTBEAT_120_BPM, true)
			ambiance_sonore_active = true
			# Sons toutes les 2 à 5 secondes
			_boucle_sons_effrayants([DOOR_KNOCKING, FOOTSTEPS, BREATHING], 5.0, 7.0)
			
		Condition.NEG_BEBE_CLIGNO:
			Liste_env[2].show()
			world_environment.environment.background_energy_multiplier = 0.15
			
			# Lumière : clignotement plus lent/doux (0.5s à 1.5s)
			flicker_active = true
			_gerer_clignotement(0.5, 1.5)
			
			# Son : Bébé + Coeur
			_jouer_son_sur_random_player(HEARTBEAT_120_BPM, true)
			ambiance_sonore_active = true
			
			# Sons BEAUCOUP plus espacés (toutes les 10 à 12 secondes)
			_boucle_sons_effrayants([BABY_CRYING, BABY_SLAP], 10.0, 12.0)

# --- FONCTIONS D'AMBIANCE ---

# Modifié : Ajout de paramètres de temps pour contrôler la vitesse
func _gerer_clignotement(temps_min: float, temps_max: float) -> void:
	while flicker_active:
		var energie_cible = randf_range(0.3, 1.2)
		var duree_transition = randf_range(temps_min, temps_max)
		
		# Utilisation d'un Tween pour faire une transition "douce" au lieu de brutale
		var tween = create_tween()
		tween.tween_property(spot_light_3d, "light_energy", energie_cible, duree_transition)
		
		await tween.finished
		
		# Petite pause aléatoire
		if randf() > 0.6:
			await get_tree().create_timer(randf_range(0.1, 0.5)).timeout

# Modifié : Ajout de paramètres min/max pour espacer les sons
func _boucle_sons_effrayants(liste_sons_possibles: Array, delai_min: float, delai_max: float) -> void:
	while ambiance_sonore_active:
		# Attendre le délai paramétré
		var delai = randf_range(delai_min, delai_max)
		await get_tree().create_timer(delai).timeout
		
		if not ambiance_sonore_active: break
		
		var son_choisi = liste_sons_possibles.pick_random()
		_jouer_son_sur_random_player(son_choisi, false)

func _jouer_son_sur_random_player(stream_audio: AudioStream, loop: bool = false) -> void:
	var player_choisi: AudioStreamPlayer3D = liste_audio_streamer.pick_random()
	player_choisi.stream = stream_audio
	player_choisi.play()

# --- UTILITAIRES VISUELS ---

func changer_couleur_bouton(bouton: StaticBody3D, couleur: Color) -> void:
	if bouton.has_method("get_active_material"):
		var mat = bouton.get_active_material()
		if mat: mat.albedo_color = couleur
	else:
		var mesh = bouton.get_node_or_null("Mesh")
		if mesh and mesh.get_active_material(0):
			mesh.get_active_material(0).albedo_color = couleur

func clignoter_feedback(bouton: StaticBody3D, color: Color):
	changer_couleur_bouton(bouton, color)
	await get_tree().create_timer(0.2).timeout
	changer_couleur_bouton(bouton, COLOR_OFF)

# --- 9. DATA LOGGING ---
func _preparer_fichier_csv() -> void:
	if not FileAccess.file_exists(file_path):
		var file = FileAccess.open(file_path, FileAccess.WRITE)
		file.store_line("Trial_ID;Condition;Bloc;Score;Time_Total;Result;Sequence_Target")
		file.close()

func enregistrer_donnees_csv(succes: bool, score: int, temps: float) -> void:
	var trial_data = liste_essais[current_trial_index]
	var mode = FileAccess.READ_WRITE if FileAccess.file_exists(file_path) else FileAccess.WRITE
	var file = FileAccess.open(file_path, mode)
	if file:
		file.seek_end()
		var seq_names = []
		for b in sequence_cible: seq_names.append(b.name)
		var line = "%d;%s;%d;%d;%.3f;%s;%s" % [
			trial_data.id, Condition.keys()[trial_data.condition], trial_data.bloc,
			score, temps, "SUCCESS" if succes else "FAIL", str(seq_names)
		]
		file.store_line(line)
		file.flush()
		file.close()

func afficher_contenu_csv_console() -> void:
	print("\n\n===== CSV START =====")
	if FileAccess.file_exists(file_path):
		var file = FileAccess.open(file_path, FileAccess.READ)
		print(file.get_as_text())
		file.close()
	print("===== CSV END =====\n\n")

func fin_experience() -> void:
	indication.text = "--- EXPERIENCE TERMINEE ---"
	_reset_ambiance()
	Liste_env[0].show()
	afficher_contenu_csv_console()

# --- FONCTION D'AFFICHAGE FILTRÉE (MODIFIÉE) ---
func afficher_dernieres_lignes_csv() -> void:
	if not FileAccess.file_exists(file_path):
		return

	var file = FileAccess.open(file_path, FileAccess.READ)
	var content = file.get_as_text()
	file.close()
	
	# On découpe le texte en liste de lignes
	var lines = content.split("\n", false) 
	var total_lines = lines.size()
	
	print("\n\n===== CSV (16 PREMIERES DES 31 DERNIERES) =====")
	
	# 1. On détermine le début du bloc des 31 dernières lignes
	# Si on a moins de 31 lignes, on commence à 0.
	var start_index = max(0, total_lines - 35)
	
	# 2. On détermine la fin de l'affichage (16 lignes après le début du bloc)
	# On s'assure de ne pas dépasser la fin du fichier (min)
	var end_index = min(total_lines, start_index + 20)
	
	# 3. Boucle d'affichage
	for i in range(start_index, end_index):
		print(lines[i])
			
	print("===============================================\n")

# --- PROCESS SECURISE ---
func _process(delta: float) -> void:
	#afficher_dernieres_lignes_csv()
	pass
