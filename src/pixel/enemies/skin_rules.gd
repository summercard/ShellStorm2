extends RefCounted
## Presentation only. Keys are live Enemy3D identities, never new spawn profiles.
## The flying book, robot splits, and ranged variations keep different silhouettes.
const MANOR := {
	"egt_bullet_kin": "manor_87",
	"egt_bandana_kin": "manor_97",
	"egt_veteran_kin": "manor_93",
	"egt_cardinal": "egt_cardinal",
	"egt_hollowpoint": "manor_85",
	"egt_red_shotgun": "manor_98",
	"egt_blue_shotgun": "manor_99",
	"egt_veteran_shotgun": "manor_100",
	"egt_blobulon": "manor_95",
	"egt_blobuloid": "manor_89",
	"egt_blobulin": "manor_101",
	"egt_chancebulon": "manor_102",
	"egt_pinhead": "manor_103",
	"egt_nitra": "manor_104",
	"egt_bullat": "manor_86",
	"egt_king_bullat": "manor_91",
	"egt_bookllet": "manor_88",
	"egt_blue_bookllet": "manor_94",
	"egt_green_bookllet": "extra_77",
	"egt_gunsinger": "manor_105",
	"egt_gunjurer": "egt_gunjurer",
	"egt_gigi": "manor_92",
	"egt_shotgat": "extra_75",
	"egt_grenat": "extra_73",
	"egt_spirat": "extra_82",
	"egt_keybullet_kin": "manor_90",
	"egt_chance_kin": "manor_106",
	"egt_confirmed": "egt_confirmed",
	"egt_mimic": "manor_107",
	"egt_gun_fairy": "extra_74",
	"egt_gripmaster": "manor_108",
	"egt_gun_nut": "manor_96",
	"egt_chain_gunner": "extra_83",
	"elite_arms_taker": "elite_arms_taker",
}

static func resolve(id: String, level: String, boss: bool) -> String:
	# Several floors share the monitor's content ID. A protected encounter
	# always uses the original encounter, including when the actor is reused.
	if boss and level == "expedition_00":
		return ""
	if level == "expedition_03":
		return MANOR.get(id, id)
	return id

static func height(id: String, original: float, entry: Dictionary) -> float:
	if id in ["melee_chaser", "melee_chaser_strong"]:
		return original * 1.30
	if id in ["crt_lasher", "crt_shooter", "crt_orb", "interferer_a"]:
		return original * 1.20
	if id.begins_with("manor_"):
		return entry.height
	# A giant-insect concept may be much larger than its combat proxy.
	if id.begins_with("extra_"):
		return clampf(entry.height, original * .85, original * 1.20)
	return original
