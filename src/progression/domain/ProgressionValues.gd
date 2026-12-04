extends RefCounted
## Shared validation for JSON-backed value types; Godot decodes JSON integers as floats.

const MAX_SAFE_INTEGER := 9007199254740991

static func is_integer(value: Variant, low: int = 0, high: int = MAX_SAFE_INTEGER) -> bool:
	if value is int:
		return value >= low and value <= high
	return value is float and is_finite(value) and value >= float(low) and value <= float(high) and floorf(value) == value

static func is_id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length() <= 256 and value.strip_edges() == value

static func is_run_id(value: Variant) -> bool:
	# Leave room for the enclosing settlement namespace in a stable transaction ID.
	return is_id(value) and value.length() <= 220

static func is_finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

## Reject nodes, callables and other engine-owned values before copying a payload.
static func is_json_value(value: Variant, depth := 0) -> bool:
	if depth > 64:
		return false
	if value is Dictionary:
		for key: Variant in value:
			if not key is String or not is_json_value(value[key], depth + 1):
				return false
		return true
	if value is Array:
		for item: Variant in value:
			if not is_json_value(item, depth + 1):
				return false
		return true
	return value == null or value is bool or value is String or is_finite_number(value)
