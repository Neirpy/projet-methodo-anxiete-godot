extends StaticBody3D
class_name InteractiveButton

# --- 1. SIGNAUX (POUR LE MANAGER) ---
# C'est ce qui permet de dire au Manager "J'ai été touché !"
signal interacted(bouton_ref)

# --- 2. VARIABLES VISUELLES & AUDIO ---
@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var audio: AudioStreamPlayer = $AudioStreamPlayer

# Référence au Mesh pour changer la couleur (Logique Simon)
@onready var mesh_instance: MeshInstance3D = get_node_or_null("Mesh")

# --- 3. ETATS ---
var is_pressed: bool = false
@export var can_interact: bool = true # Décocher pour désactiver le bouton manuellement

func _ready() -> void:
	# Recherche automatique du Mesh si pas trouvé directement (pour le changement de couleur)
	if mesh_instance == null and get_child_count() > 0:
		for child in get_children():
			if child is MeshInstance3D:
				mesh_instance = child
				break

# --- 4. INTERACTION PHYSIQUE (MAIN VR) ---
# Connectez le signal body_entered de votre Area3D à cette fonction via l'éditeur
func _on_interactive_area_body_entered(_body: Node3D) -> void:
	if can_interact and not is_pressed:
		_activer_bouton()

# Connectez le signal body_exited de votre Area3D à cette fonction via l'éditeur
func _on_interactive_area_body_exited(_body: Node3D) -> void:
	if is_pressed:
		_relacher_bouton()

# --- 5. INTERACTION RAYCAST (POINTEUR DISTANCE - OPTIONNEL) ---
# Gardez ceci si vous voulez aussi pouvoir cliquer avec le laser
func interact() -> void:
	if can_interact and not is_pressed:
		_activer_bouton()
		# Pour un clic laser, on relâche automatiquement après un court délai
		await get_tree().create_timer(0.2).timeout
		_relacher_bouton()

# --- LOGIQUE INTERNE ---

func _activer_bouton() -> void:
	is_pressed = true
	
	# 1. Feedback local (Son + Animation qui enfonce le bouton)
	if anim: anim.play("pressedDown")
	if audio: audio.play()
	
	# 2. Prévenir le Manager (CRUCIAL)
	print("Bouton activé : ", name)
	emit_signal("interacted", self)

func _relacher_bouton() -> void:
	is_pressed = false
	if anim: anim.play("pressedUp")

# --- UTILITAIRE COULEUR (POUR LE MANAGER) ---
# Cette fonction permet de récupérer le matériau facilement depuis l'extérieur
func get_active_material() -> StandardMaterial3D:
	if mesh_instance:
		# Adaptez l'index (0) si votre bouton a plusieurs matériaux
		var mat = mesh_instance.get_active_material(0)
		if mat is StandardMaterial3D:
			return mat
	return null
