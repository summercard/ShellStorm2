class_name WeaponTalentAttack
extends RefCounted

var resolver: WeakRef
var root_attack_id := ""
var owner_epoch := 0
var remaining := 32
var mode := ""
var full_charge := false
var auxiliary_kind := ""
var nodes: Array = []
var config: Dictionary = {}
var origin := Vector3.ZERO
var pushed: Dictionary = {}
var triggered: Dictionary = {}


func allows(id: String) -> bool:
	return id in nodes


func claim_once(key: String) -> bool:
	if triggered.has(key):
		return false
	triggered[key] = true
	return true


func dispatch(event: String, projectile: Node3D, target: Node3D = null, generation := 0) -> void:
	var owner: Object = resolver.get_ref() if resolver != null else null
	if is_instance_valid(owner):
		owner.call("resolve_projectile_event", self, event, projectile, target, generation)
