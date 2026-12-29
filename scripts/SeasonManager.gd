extends RefCounted

const SAVE_PATH := "user://season_save.json"
const SAVE_VERSION := 1
const CLUB_COUNT_OPTIONS := [4, 6, 8, 10]
const CLUB_POOL := [
	{"name": "Northbridge", "color": "#d62828"},
	{"name": "Riverside", "color": "#1d4ed8"},
	{"name": "Kingsport", "color": "#15803d"},
	{"name": "Hillcrest", "color": "#facc15"},
	{"name": "Eastgate", "color": "#ea580c"},
	{"name": "Stonefield", "color": "#7c3aed"},
	{"name": "Harbour", "color": "#0e7490"},
	{"name": "Westvale", "color": "#be185d"},
	{"name": "Oakmont", "color": "#64748b"},
	{"name": "Redwood", "color": "#f1f5f9"},
]


static func create_season(
	club_count: int,
	user_club: int,
	seed_value: int = -1,
	path: String = SAVE_PATH
) -> Dictionary:
	var count := club_count
	if not CLUB_COUNT_OPTIONS.has(count):
		count = 6
	var selected_club := clampi(user_club, 0, count - 1)

	if seed_value < 0:
		var seed_rng := RandomNumberGenerator.new()
		seed_rng.randomize()
		seed_value = seed_rng.randi_range(1, 1000000000)

	var clubs: Array = []
	var strength_rng := RandomNumberGenerator.new()
	strength_rng.seed = seed_value + 7919
	for index in range(count):
		var template: Dictionary = CLUB_POOL[index % CLUB_POOL.size()]
		clubs.append({
			"name": String(template["name"]),
			"color": String(template["color"]),
			"strength": strength_rng.randi_range(55, 82),
		})

	var season := {
		"version": SAVE_VERSION,
		"seed": int(seed_value),
		"club_count": count,
		"user_club": selected_club,
		"clubs": clubs,
		"fixtures": _generate_fixtures(count),
		"active_fixture": -1,
		"created": int(Time.get_unix_time_from_system()),
	}
	save_season(season, path)
	return season


static func load_season(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if parsed == null:
		return {}
	return _normalize_season(parsed)


static func save_season(season: Dictionary, path: String = SAVE_PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(season))
	file.close()


static func delete_save(path: String = SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func is_season_complete(season: Dictionary) -> bool:
	if season.is_empty():
		return false
	var fixtures: Array = season.get("fixtures", [])
	if fixtures.is_empty():
		return false
	for fixture in fixtures:
		if not bool(fixture.get("played", false)):
			return false
	return true


static func compute_standings(season: Dictionary) -> Array:
	var clubs: Array = season.get("clubs", [])
	var rows: Array = []
	for index in range(clubs.size()):
		var club: Dictionary = clubs[index]
		rows.append({
			"club": index,
			"club_name": String(club.get("name", "Club")),
			"club_color": String(club.get("color", "#d62828")),
			"played": 0,
			"wins": 0,
			"draws": 0,
			"losses": 0,
			"goals_for": 0,
			"goals_against": 0,
			"goal_difference": 0,
			"points": 0,
			"form": [],
		})

	var fixtures: Array = season.get("fixtures", [])
	for fixture in fixtures:
		if not bool(fixture.get("played", false)):
			continue
		var home := int(fixture.get("home", 0))
		var away := int(fixture.get("away", 1))
		if home < 0 or home >= rows.size() or away < 0 or away >= rows.size():
			continue
		var home_goals := int(fixture.get("home_goals", 0))
		var away_goals := int(fixture.get("away_goals", 0))

		rows[home]["played"] = int(rows[home]["played"]) + 1
		rows[away]["played"] = int(rows[away]["played"]) + 1
		rows[home]["goals_for"] = int(rows[home]["goals_for"]) + home_goals
		rows[home]["goals_against"] = int(rows[home]["goals_against"]) + away_goals
		rows[away]["goals_for"] = int(rows[away]["goals_for"]) + away_goals
		rows[away]["goals_against"] = int(rows[away]["goals_against"]) + home_goals

		var home_result := "D"
		var away_result := "D"
		if home_goals > away_goals:
			home_result = "W"
			away_result = "L"
			rows[home]["wins"] = int(rows[home]["wins"]) + 1
			rows[home]["points"] = int(rows[home]["points"]) + 3
			rows[away]["losses"] = int(rows[away]["losses"]) + 1
		elif home_goals < away_goals:
			home_result = "L"
			away_result = "W"
			rows[away]["wins"] = int(rows[away]["wins"]) + 1
			rows[away]["points"] = int(rows[away]["points"]) + 3
			rows[home]["losses"] = int(rows[home]["losses"]) + 1
		else:
			rows[home]["draws"] = int(rows[home]["draws"]) + 1
			rows[away]["draws"] = int(rows[away]["draws"]) + 1
			rows[home]["points"] = int(rows[home]["points"]) + 1
			rows[away]["points"] = int(rows[away]["points"]) + 1
		rows[home]["form"].append(home_result)
		rows[away]["form"].append(away_result)

	for row in rows:
		var goal_difference := int(row["goals_for"]) - int(row["goals_against"])
		row["goal_difference"] = goal_difference
		row["sort_key"] = -int(row["points"]) * 1000000000 - goal_difference * 1000000 - int(row["goals_for"]) * 1000 + int(row["club"])

	rows.sort_custom(func(a, b): return int(a["sort_key"]) < int(b["sort_key"]))
	return rows


static func get_champion(season: Dictionary) -> Dictionary:
	if not is_season_complete(season):
		return {}
	var standings := compute_standings(season)
	if standings.is_empty():
		return {}
	return standings[0]


static func begin_next_user_match(path: String = SAVE_PATH) -> Dictionary:
	var season := load_season(path)
	if season.is_empty():
		return {}
	var fixtures: Array = season["fixtures"]
	var active := int(season["active_fixture"])
	if active >= 0 and active < fixtures.size() and not bool(fixtures[active]["played"]):
		return {
			"fixture_index": active,
			"fixture": fixtures[active].duplicate(true),
			"season": season,
			"resume": true,
		}

	var user_club := int(season["user_club"])
	var best_index := -1
	var best_round := 1000000
	for index in range(fixtures.size()):
		var fixture: Dictionary = fixtures[index]
		if bool(fixture["played"]):
			continue
		if int(fixture["home"]) != user_club and int(fixture["away"]) != user_club:
			continue
		var round_number := int(fixture["round"])
		if round_number < best_round:
			best_round = round_number
			best_index = index
	if best_index < 0:
		return {}

	season["active_fixture"] = best_index
	save_season(season, path)
	return {
		"fixture_index": best_index,
		"fixture": fixtures[best_index].duplicate(true),
		"season": season,
		"resume": false,
	}


static func complete_active_fixture(
	home_goals: int,
	away_goals: int,
	path: String = SAVE_PATH
) -> Dictionary:
	var season := load_season(path)
	if season.is_empty():
		return season
	var fixtures: Array = season["fixtures"]
	var active := int(season["active_fixture"])
	if active < 0 or active >= fixtures.size() or bool(fixtures[active]["played"]):
		season["active_fixture"] = -1
		save_season(season, path)
		return season

	var played_fixture: Dictionary = fixtures[active]
	played_fixture["played"] = true
	played_fixture["home_goals"] = clampi(int(home_goals), 0, 20)
	played_fixture["away_goals"] = clampi(int(away_goals), 0, 20)
	fixtures[active] = played_fixture
	var played_round := int(played_fixture["round"])
	var clubs: Array = season["clubs"]
	var seed_value := int(season["seed"])

	for index in range(fixtures.size()):
		var fixture: Dictionary = fixtures[index]
		if bool(fixture["played"]):
			continue
		if int(fixture["round"]) <= played_round:
			var result := _simulate_background_fixture(
				int(fixture["home"]),
				int(fixture["away"]),
				clubs,
				seed_value,
				int(fixture["round"]),
				index
			)
			fixture["played"] = true
			fixture["home_goals"] = int(result[0])
			fixture["away_goals"] = int(result[1])
			fixtures[index] = fixture

	season["fixtures"] = fixtures
	season["active_fixture"] = -1
	save_season(season, path)
	return season


static func get_active_match_config(path: String = SAVE_PATH) -> Dictionary:
	var season := load_season(path)
	if season.is_empty():
		return {}
	var fixtures: Array = season["fixtures"]
	var active := int(season["active_fixture"])
	if active < 0 or active >= fixtures.size():
		return {}
	var fixture: Dictionary = fixtures[active]
	if bool(fixture["played"]):
		return {}
	var clubs: Array = season["clubs"]
	var home_index := int(fixture["home"])
	var away_index := int(fixture["away"])
	if home_index < 0 or home_index >= clubs.size() or away_index < 0 or away_index >= clubs.size():
		return {}
	var home_club: Dictionary = clubs[home_index]
	var away_club: Dictionary = clubs[away_index]
	return {
		"home_name": String(home_club["name"]),
		"away_name": String(away_club["name"]),
		"home_color": String(home_club["color"]),
		"away_color": String(away_club["color"]),
		"home_formation": "4-3-3",
		"away_formation": "4-4-2",
		"home_pressing": "balanced",
		"away_pressing": "balanced",
		"match_minutes": 90,
		"simulation_speed": 1,
		"fixture_index": active,
	}


static func get_upcoming_fixtures(season: Dictionary, limit: int = 6) -> Array:
	var fixtures: Array = season.get("fixtures", [])
	if fixtures.is_empty():
		return []
	var user_club := int(season.get("user_club", 0))
	var active := int(season.get("active_fixture", -1))
	var chosen: Array = []
	var focus_round := -1

	if active >= 0 and active < fixtures.size() and not bool(fixtures[active]["played"]):
		chosen.append(active)
		focus_round = int(fixtures[active]["round"])
	else:
		for index in range(fixtures.size()):
			var fixture: Dictionary = fixtures[index]
			if bool(fixture["played"]):
				continue
			if int(fixture["home"]) == user_club or int(fixture["away"]) == user_club:
				chosen.append(index)
				focus_round = int(fixture["round"])
				break

	if focus_round >= 0:
		for index in range(fixtures.size()):
			if chosen.size() >= limit:
				break
			if chosen.has(index):
				continue
			var fixture: Dictionary = fixtures[index]
			if not bool(fixture["played"]) and int(fixture["round"]) == focus_round:
				chosen.append(index)

	for index in range(fixtures.size()):
		if chosen.size() >= limit:
			break
		if chosen.has(index):
			continue
		if not bool(fixtures[index]["played"]):
			chosen.append(index)

	var result: Array = []
	for index in chosen:
		var fixture: Dictionary = fixtures[index]
		result.append({
			"index": index,
			"round": int(fixture["round"]),
			"home": int(fixture["home"]),
			"away": int(fixture["away"]),
		})
	return result


static func get_recent_results(season: Dictionary, limit: int = 8) -> Array:
	var fixtures: Array = season.get("fixtures", [])
	var played: Array = []
	for index in range(fixtures.size()):
		var fixture: Dictionary = fixtures[index]
		if not bool(fixture.get("played", false)):
			continue
		played.append({
			"index": index,
			"round": int(fixture["round"]),
			"home": int(fixture["home"]),
			"away": int(fixture["away"]),
			"home_goals": int(fixture["home_goals"]),
			"away_goals": int(fixture["away_goals"]),
			"order_key": int(fixture["round"]) * 10000 + index,
		})
	played.sort_custom(func(a, b): return int(a["order_key"]) > int(b["order_key"]))
	return played.slice(0, mini(limit, played.size()))


static func _generate_fixtures(club_count: int) -> Array:
	var fixtures: Array = []
	if club_count < 2 or club_count % 2 != 0:
		return fixtures
	var rounds := club_count - 1
	var half := club_count / 2
	var rotation: Array = []
	for team in range(1, club_count):
		rotation.append(team)
	var fixed_team := 0

	for round_index in range(rounds):
		var pairs: Array = []
		pairs.append([fixed_team, rotation[0]])
		for index in range(1, half):
			pairs.append([rotation[index], rotation[club_count - 1 - index]])

		for pair_index in range(pairs.size()):
			var home := int(pairs[pair_index][0])
			var away := int(pairs[pair_index][1])
			if (round_index + pair_index) % 2 == 1:
				var temporary := home
				home = away
				away = temporary
			fixtures.append({
				"round": round_index + 1,
				"home": home,
				"away": away,
				"played": false,
				"home_goals": 0,
				"away_goals": 0,
			})

		var last_team = rotation.pop_back()
		rotation.push_front(last_team)

	var first_half_count := fixtures.size()
	for index in range(first_half_count):
		var original: Dictionary = fixtures[index]
		fixtures.append({
			"round": int(original["round"]) + rounds,
			"home": int(original["away"]),
			"away": int(original["home"]),
			"played": false,
			"home_goals": 0,
			"away_goals": 0,
		})

	fixtures.sort_custom(func(a, b): return int(a["round"]) * 1000 + int(a["home"]) < int(b["round"]) * 1000 + int(b["home"]))
	return fixtures


static func _simulate_background_fixture(
	home_index: int,
	away_index: int,
	clubs: Array,
	seed_value: int,
	round_number: int,
	fixture_index: int
) -> Array:
	if home_index < 0 or home_index >= clubs.size() or away_index < 0 or away_index >= clubs.size():
		return [0, 0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + round_number * 10007 + home_index * 131 + away_index * 17 + fixture_index * 3 + 5

	var home_strength := float(clubs[home_index].get("strength", 65))
	var away_strength := float(clubs[away_index].get("strength", 65))
	var difference := home_strength - away_strength
	var home_expected := clampf(1.30 + difference * 0.032 + (home_strength - 68.0) * 0.012, 0.35, 3.2)
	var away_expected := clampf(1.02 - difference * 0.032 + (away_strength - 68.0) * 0.012, 0.25, 2.8)

	var home_goals := clampi(_sample_poisson(rng, home_expected), 0, 6)
	var away_goals := clampi(_sample_poisson(rng, away_expected), 0, 6)
	return [home_goals, away_goals]


static func _sample_poisson(rng: RandomNumberGenerator, expected_goals: float) -> int:
	var limit := exp(-maxf(expected_goals, 0.05))
	var goals := 0
	var product := 1.0
	while true:
		goals += 1
		product *= rng.randf()
		if product <= limit:
			break
	return goals - 1


static func _normalize_season(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var data: Dictionary = raw
	var clubs_raw = data.get("clubs", [])
	var fixtures_raw = data.get("fixtures", [])
	if not (clubs_raw is Array) or not (fixtures_raw is Array):
		return {}

	var clubs: Array = []
	for club_raw in clubs_raw:
		if not (club_raw is Dictionary):
			return {}
		clubs.append({
			"name": String(club_raw.get("name", "Club")),
			"color": String(club_raw.get("color", "#d62828")),
			"strength": int(club_raw.get("strength", 65)),
		})
	if clubs.size() < 2:
		return {}

	var fixtures: Array = []
	for fixture_raw in fixtures_raw:
		if not (fixture_raw is Dictionary):
			return {}
		var home := clampi(int(fixture_raw.get("home", 0)), 0, clubs.size() - 1)
		var away := clampi(int(fixture_raw.get("away", 1)), 0, clubs.size() - 1)
		fixtures.append({
			"round": maxi(1, int(fixture_raw.get("round", 1))),
			"home": home,
			"away": away,
			"played": bool(fixture_raw.get("played", false)),
			"home_goals": clampi(int(fixture_raw.get("home_goals", 0)), 0, 20),
			"away_goals": clampi(int(fixture_raw.get("away_goals", 0)), 0, 20),
		})
	if fixtures.is_empty():
		return {}

	fixtures.sort_custom(func(a, b): return int(a["round"]) * 1000 + int(a["home"]) < int(b["round"]) * 1000 + int(b["home"]))

	var active := int(data.get("active_fixture", -1))
	if active < 0 or active >= fixtures.size() or bool(fixtures[active]["played"]):
		active = -1

	return {
		"version": SAVE_VERSION,
		"seed": int(data.get("seed", 1)),
		"club_count": clubs.size(),
		"user_club": clampi(int(data.get("user_club", 0)), 0, clubs.size() - 1),
		"clubs": clubs,
		"fixtures": fixtures,
		"active_fixture": active,
		"created": int(data.get("created", 0)),
	}
