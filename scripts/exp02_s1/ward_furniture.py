"""Wall-mounted room banks. Each footprint is one blocking bank of existing whitebox props."""

# Plan coordinates relative to room centre. Make each bank one continuous proxy
# so the chase cannot snag in the gaps between individual beds or cupboards.
RECEPTION = "L14_desk_bank"
WARD = "L15_bed_bank"
SHELVES = "L16_storage_bank"
DIVIDER = "L17_screen_bank"
TABLE = "L18_theatre_bank"
BENCH = "L19_seat_bank"
PROTOTYPES = {
    key: dict(label=label, category="large", size=size, phase="S1 structural whitebox")
    for key, label, size in (
        (RECEPTION, "挂号长台", [9.0, 3.0, 1.65]),
        (WARD, "成组病床", [6.0, 2.4, 1.05]),
        (SHELVES, "背靠背药柜", [5.0, 1.8, 2.15]),
        (DIVIDER, "连排隔断", [6.5, 1.0, 1.95]),
        (TABLE, "手术台与器械车", [4.2, 2.0, 1.40]),
        (BENCH, "双排候诊椅", [8.0, 2.2, 1.0]),
    )
}

# (prototype, wall, distance along wall from room centre, optional inward turn).
# Positive offsets go east on N/S walls and south on E/W walls.
ROOMS = {
    3: {
        "room_01": [
            (RECEPTION, "E", -4, True), (DIVIDER, "W", -6, True),
            (BENCH, "W", 3), (WARD, "W", 13),
            (BENCH, "S", 5), (SHELVES, "N", -8),
            (TABLE, "E", -12), (SHELVES, "E", 10),
        ],
        "room_02": [
            (BENCH, "S", -5), (BENCH, "W", 4, True),
            (RECEPTION, "W", -6, True), (DIVIDER, "W", -13),
            (BENCH, "N", -9), (SHELVES, "N", 14),
            (SHELVES, "E", 3), (BENCH, "E", -8),
        ],
        "branch_a": [(SHELVES, "W", 3), (SHELVES, "E", -3), (TABLE, "E", 5, True)],
        "corner_hall": [
            (SHELVES, "W", -6), (TABLE, "E", -2, True),
            (WARD, "E", 6), (DIVIDER, "N", -6),
        ],
        "room_04": [
            (WARD, "W", -11), (WARD, "E", -12),
            (DIVIDER, "W", 5, True), (SHELVES, "E", 6, True),
            (WARD, "S", -5), (WARD, "S", 6), (TABLE, "N", -1),
        ],
        "room_20_a1": [(TABLE, "S", 4, True), (DIVIDER, "S", -2)],
        "room_20_a2": [(WARD, "S", 3), (SHELVES, "W", -4, True)],
        "room_20_a3": [(DIVIDER, "W", -3), (TABLE, "E", 3, True)],
        "room_20_a4": [(SHELVES, "E", -3), (SHELVES, "E", 4, True)],
        "room_20_a5": [(TABLE, "N", -4, True), (WARD, "E", 2)],
        "room_20_b1": [(WARD, "W", 1), (WARD, "E", 4, True)],
        "room_20_b2": [(WARD, "W", 2), (WARD, "E", -2)],
        "room_20_b3": [(TABLE, "N", 4, True), (DIVIDER, "W", 1)],
        "room_20_b4": [(TABLE, "E", -4, True), (SHELVES, "S", -2)],
        "room_20_b5": [(WARD, "W", 1), (TABLE, "W", -6, True)],
        "room_20_b6": [(SHELVES, "W", 3), (SHELVES, "E", -4, True)],
        "room_20_b7": [(TABLE, "N", 3, True), (SHELVES, "W", -1)],
        "room_20_b8": [(DIVIDER, "N", -2), (TABLE, "E", 4, True)],
    },
    2: {
        "branch_c": [(TABLE, "W", 3.5, True), (SHELVES, "E", 0)],
        "branch_d": [(DIVIDER, "W", 0), (TABLE, "E", -3.5, True)],
        "branch_e": [(SHELVES, "W", 3.5, True), (SHELVES, "E", -1)],
    },
    1: {
        "theatre": [(TABLE, "E", -3.5, True), (TABLE, "W", 3.5, True)],
        "branch_b": [(SHELVES, "W", 3, True), (TABLE, "E", -2)],
        "branch_a": [(SHELVES, "W", 3.2, True), (SHELVES, "E", 0)],
    },
}


def wall_banks(floor, room, inset):
    sx, sy = room["size"]
    for proto, wall, offset, *turn in ROOMS[floor].get(room["key"], []):
        length, depth, _ = PROTOTYPES[proto]["size"]
        side = wall in ("E", "W")
        inward = bool(turn and turn[0])
        span = length if inward else depth
        edge = (sx if side else sy) / 2 - inset - span / 2
        if wall in ("N", "W"):
            edge = -edge
        x, y = (edge, offset) if side else (offset, edge)
        yield proto, round(x, 3), round(y, 3), 90 if side != inward else 0
