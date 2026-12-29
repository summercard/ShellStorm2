class_name CharacterExpressionCatalog
extends RefCounted
## The pixel rig interprets these expression IDs without loading accessory scenes..
const ENTRIES := {
	"neutral": {"asset_id": "CHR-PLY-BUNNY01-EXPR-NEUTRAL", "name": "平静", "kind": "emotion", "color": Color("#21bfff"), "blink_enabled": true},
	"happy": {"asset_id": "CHR-PLY-BUNNY01-EXPR-HAPPY", "name": "开心", "kind": "emotion", "color": Color("#29e9ff"), "blink_enabled": true},
	"sad": {"asset_id": "CHR-PLY-BUNNY01-EXPR-SAD", "name": "难过", "kind": "emotion", "color": Color("#777bff"), "blink_enabled": true},
	"angry": {"asset_id": "CHR-PLY-BUNNY01-EXPR-ANGRY", "name": "生气", "kind": "emotion", "color": Color("#ff3028"), "blink_enabled": true},
	"surprised": {"asset_id": "CHR-PLY-BUNNY01-EXPR-SURPRISED", "name": "惊讶", "kind": "emotion", "color": Color("#ffe45c"), "blink_enabled": true},
	"love": {"asset_id": "CHR-PLY-BUNNY01-EXPR-LOVE", "name": "爱心", "kind": "emotion", "color": Color("#ff6abb"), "blink_enabled": true},
	"question": {"asset_id": "CHR-PLY-BUNNY01-EXPR-QUESTION", "name": "疑问", "kind": "symbol", "color": Color("#ffd24a"), "blink_enabled": false},
	"alert": {"asset_id": "CHR-PLY-BUNNY01-EXPR-ALERT", "name": "警示", "kind": "symbol", "color": Color("#a1fff2"), "blink_enabled": false},
}

static func has_expression(id: String) -> bool:
	return ENTRIES.has(id)

static func get_definition(id: String) -> Dictionary:
	return (ENTRIES.get(id, {}) as Dictionary).duplicate()

static func get_ids() -> Array[String]:
	var result: Array[String] = []
	for id in ENTRIES:
		result.append(str(id))
	return result
