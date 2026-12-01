## Floor plan data for the U-shaped ("П") three-storey school.
## Units are metres. X runs along the front facade, Z goes from the front (z=0) back
## towards the courtyard. Every floor shares the same structural grid; room use differs.
class_name SchoolLayout
extends RefCounted

const FH := 3.6          # floor-to-floor height
const CH := 3.3          # clear ceiling height
const WT := 0.2          # interior wall thickness
const EXT_T := 0.35      # exterior wall thickness
const DOOR_H := 2.15
const FLOORS := 3

const BAR_ROOM_Z := Vector2(0.0, 8.5)      # bar rooms span z 0..8.5
const BAR_CORR := Rect2(8.5, 8.5, 47.0, 3.5)  # x 8.5..55.5, z 8.5..12
const L_CORR := Rect2(8.5, 12.0, 3.5, 38.0)    # x 8.5..12,  z 12..50
const R_CORR := Rect2(52.0, 12.0, 3.5, 38.0)   # x 52..55.5, z 12..50
const COURTYARD := Rect2(12.0, 12.0, 40.0, 38.0)
const ENTRANCE_X := Vector2(30.0, 34.0)        # main doors in the front facade (floor 0)
const COURTYARD_DOOR_X := Vector2(31.0, 33.0)

# [start, end, type]; bar runs along X (x 8.5..55.5), wings along Z (z 12..44)
const BAR := [
	[[8.5, 17.0, "admin"], [17.0, 26.0, "medical"], [26.0, 38.0, "hall"], [38.0, 46.5, "classroom"], [46.5, 55.5, "classroom"]],
	[[8.5, 26.0, "library"], [26.0, 38.0, "teachers"], [38.0, 46.5, "computer"], [46.5, 55.5, "classroom"]],
	[[8.5, 38.0, "assembly"], [38.0, 46.5, "classroom"], [46.5, 55.5, "lab"]],
]
const LEFT := [
	[[12.0, 30.0, "canteen"], [30.0, 36.0, "kitchen"], [36.0, 44.0, "classroom"]],
	[[12.0, 22.0, "lab"], [22.0, 30.0, "classroom"], [30.0, 37.0, "archive"], [37.0, 44.0, "classroom"]],
	[[12.0, 22.0, "classroom"], [22.0, 30.0, "lab"], [30.0, 37.0, "storage"], [37.0, 44.0, "technical"]],
]
const RIGHT := [
	[[12.0, 34.0, "gym"], [34.0, 40.0, "changing"], [40.0, 44.0, "sports_storage"]],
	[[12.0, 20.0, "music"], [20.0, 28.0, "classroom"], [28.0, 36.0, "classroom"], [36.0, 44.0, "admin"]],
	[[12.0, 22.0, "classroom"], [22.0, 32.0, "classroom"], [32.0, 38.0, "technical"], [38.0, 44.0, "storage"]],
]
const CORNER_L := ["janitor", "archive", "storage"]
const CORNER_R := ["technical", "storage", "technical"]

const ROOM_NAMES := {
	"admin": "Администрация", "medical": "Медкабинет", "hall": "Входной холл", "classroom": "Кабинет",
	"library": "Библиотека", "teachers": "Учительская", "computer": "Компьютерный класс", "assembly": "Актовый зал",
	"lab": "Лаборатория", "canteen": "Столовая", "kitchen": "Кухня", "archive": "Архив", "storage": "Склад",
	"technical": "Техническое помещение", "gym": "Спортзал", "changing": "Раздевалка", "sports_storage": "Спортинвентарь",
	"music": "Кабинет музыки", "janitor": "Подсобка", "stairs": "Лестница", "corridor": "Коридор",
}
const WALL_PAINT := {
	"classroom": Color(0.42, 0.58, 0.5), "lab": Color(0.55, 0.6, 0.62), "library": Color(0.55, 0.45, 0.3),
	"computer": Color(0.45, 0.52, 0.6), "teachers": Color(0.58, 0.5, 0.36), "admin": Color(0.5, 0.42, 0.34),
	"medical": Color(0.7, 0.72, 0.7), "canteen": Color(0.66, 0.56, 0.3), "kitchen": Color(0.7, 0.72, 0.68),
	"gym": Color(0.35, 0.45, 0.58), "changing": Color(0.4, 0.5, 0.55), "assembly": Color(0.45, 0.2, 0.18),
	"music": Color(0.5, 0.4, 0.5), "hall": Color(0.7, 0.6, 0.32), "corridor": Color(0.72, 0.62, 0.32),
	"stairs": Color(0.42, 0.58, 0.5),
}
const BIG := ["library", "assembly", "canteen", "gym"]

static func floor_mat_name(t: String) -> String:
	match t:
		"classroom", "library", "teachers", "music", "admin", "assembly", "archive": return "wood"
		"gym": return "gym"
		"technical", "storage", "sports_storage", "janitor": return "concrete"
		"computer", "lab", "medical", "changing": return "lino"
		_: return "tile"

static func surface_for(t: String) -> String:
	match floor_mat_name(t):
		"wood": return "wood"
		"gym": return "gym"
		"concrete": return "concrete"
		"lino": return "linoleum"
		_: return "tile"
