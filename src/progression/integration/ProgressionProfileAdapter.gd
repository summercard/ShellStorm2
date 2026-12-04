class_name ProgressionProfileAdapter
extends RefCounted
## The only growth adapter that binds the formal profile owner's read interface.
## V1 foundation intentionally exposes no real progression write port.

static func bind_reader(profile_owner: Object) -> Callable:
	if not is_instance_valid(profile_owner) or not profile_owner.has_method(&"get_character_progression_snapshot"):
		return Callable()
	return Callable(profile_owner, &"get_character_progression_snapshot")
