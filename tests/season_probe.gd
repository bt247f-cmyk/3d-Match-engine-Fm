extends SceneTree

const SEASON_MANAGER = preload("res://scripts/SeasonManager.gd")
const HUB_SCENE = preload("res://scenes/SeasonHub.tscn")
const PITCH_SCENE = preload("res://scenes/MatchPitch.tscn")
const TEST_SEASON_PATH := "user://season_probe.json"
const TEST_HUB_PATH := "user://season_hub_probe.json"


func _initialize() -> void:
	var failures: Array[String] = []
	_cleanup()

	_test_generation_and_persistence(failures)
	_test_play_through(failures)
	_test_hub_ui(failures)
	_test_match_pitch_integration(failures)

	_cleanup()
	print("SEASON_PROBE failures=%d" % failures.size())
	if failures.is_empty():
		print("SEASON_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_generation_and_persistence(failures: Array[String]) -> void:
	var season: Dictionary = SEASON_MANAGER.create_season(6, 2, 12345, TEST_SEASON_PATH)
	if int(season.get("club_count", 0)) != 6:
		failures.append("season club count was not 6")
	if (season.get("clubs", []) as Array).size() != 6:
		failures.append("season did not create 6 clubs")
	if int(season.get("user_club", -1)) != 2:
		failures.append("selected club was not stored")

	var fixtures: Array = season.get("fixtures", [])
	if fixtures.size() != 30:
		failures.append("6-club double round robin should have 30 fixtures, got %d" % fixtures.size())

	var ordered_pairs := {}
	var round_teams := {}
	for fixture in fixtures:
		var home := int(fixture["home"])
		var away := int(fixture["away"])
		var round_number := int(fixture["round"])
		var key := "%d>%d" % [home, away]
		ordered_pairs[key] = int(ordered_pairs.get(key, 0)) + 1
		if not round_teams.has(round_number):
			round_teams[round_number] = []
		(round_teams[round_number] as Array).append(home)
		(round_teams[round_number] as Array).append(away)

	if ordered_pairs.size() != 30:
		failures.append("double round robin did not schedule every ordered pair")
	for key in ordered_pairs.keys():
		if int(ordered_pairs[key]) != 1:
			failures.append("ordered fixture %s appeared %d times" % [String(key), int(ordered_pairs[key])])
	if round_teams.size() != 10:
		failures.append("6-club season should have 10 rounds, got %d" % round_teams.size())
	for round_number in round_teams.keys():
		var teams: Array = round_teams[round_number]
		var unique := {}
		for team in teams:
			unique[int(team)] = true
		if teams.size() != 6 or unique.size() != 6:
			failures.append("round %d did not schedule every club exactly once" % int(round_number))

	var loaded: Dictionary = SEASON_MANAGER.load_season(TEST_SEASON_PATH)
	if loaded.is_empty():
		failures.append("saved season could not be loaded")
	else:
		if int(loaded.get("seed", 0)) != 12345 or int(loaded.get("user_club", -1)) != 2:
			failures.append("saved season lost its seed or selected club")
		if (loaded.get("fixtures", []) as Array).size() != 30:
			failures.append("saved season lost fixtures")
		var loaded_fixtures: Array = loaded.get("fixtures", [])
		if not loaded_fixtures.is_empty():
			var first: Dictionary = loaded_fixtures[0]
			if not bool(first["played"]) or int(first["round"]) < 1:
				failures.append("saved fixture state was corrupted on load")


func _test_play_through(failures: Array[String]) -> void:
	var user_club := 2
	var matches_played := 0
	var first_round_checked := false

	while matches_played < 50:
		var info: Dictionary = SEASON_MANAGER.begin_next_user_match(TEST_SEASON_PATH)
		if info.is_empty():
			break
		var fixture_index := int(info["fixture_index"])
		var fixture: Dictionary = info["fixture"]
		if bool(fixture["played"]):
			failures.append("next match selected an already played fixture")
			break
		if int(fixture["home"]) != user_club and int(fixture["away"]) != user_club:
			failures.append("next match did not involve the managed club")

		var resume_info: Dictionary = SEASON_MANAGER.begin_next_user_match(TEST_SEASON_PATH)
		if int(resume_info.get("fixture_index", -2)) != fixture_index or not bool(resume_info.get("resume", false)):
			failures.append("active fixture was not kept for resume")

		var home_goals := 1
		var away_goals := 0
		if int(fixture["away"]) == user_club:
			home_goals = 0
			away_goals = 1

		var played_round := int(fixture["round"])
		var updated: Dictionary = SEASON_MANAGER.complete_active_fixture(home_goals, away_goals, TEST_SEASON_PATH)
		if int(updated.get("active_fixture", 0)) != -1:
			failures.append("active fixture was not cleared after completion")
		var updated_fixtures: Array = updated.get("fixtures", [])
		if fixture_index < 0 or fixture_index >= updated_fixtures.size():
			failures.append("active fixture index was invalid")
			break
		var played_fixture: Dictionary = updated_fixtures[fixture_index]
		if not bool(played_fixture["played"]) or int(played_fixture["home_goals"]) != home_goals or int(played_fixture["away_goals"]) != away_goals:
			failures.append("user fixture result was not recorded")
		for other in updated_fixtures:
			if int(other["round"]) <= played_round and not bool(other["played"]):
				failures.append("background fixtures in round %d were not resolved" % played_round)
				break

		if not first_round_checked:
			first_round_checked = true
			var played_count := 0
			for other in updated_fixtures:
				if bool(other["played"]):
					played_count += 1
			if played_count != 3:
				failures.append("first 6-club round should resolve 3 fixtures, got %d" % played_count)

		matches_played += 1
		if SEASON_MANAGER.is_season_complete(updated):
			break

	if matches_played != 10:
		failures.append("expected 10 user matches in a 6-club season, got %d" % matches_played)
	var final_season: Dictionary = SEASON_MANAGER.load_season(TEST_SEASON_PATH)
	if not SEASON_MANAGER.is_season_complete(final_season):
		failures.append("season did not complete after all user fixtures")
	if not SEASON_MANAGER.begin_next_user_match(TEST_SEASON_PATH).is_empty():
		failures.append("completed season still offered another match")

	var standings: Array = SEASON_MANAGER.compute_standings(final_season)
	if standings.size() != 6:
		failures.append("final standings did not list all clubs")
	var total_played := 0
	for row in standings:
		if int(row["played"]) != 10:
			failures.append("club %s did not play 10 matches" % String(row["club_name"]))
		if int(row["wins"]) + int(row["draws"]) + int(row["losses"]) != int(row["played"]):
			failures.append("win/draw/loss totals did not add up for %s" % String(row["club_name"]))
		if int(row["points"]) != int(row["wins"]) * 3 + int(row["draws"]):
			failures.append("points were wrong for %s" % String(row["club_name"]))
		if int(row["goal_difference"]) != int(row["goals_for"]) - int(row["goals_against"]):
			failures.append("goal difference was wrong for %s" % String(row["club_name"]))
		if (row["form"] as Array).size() != int(row["played"]):
			failures.append("form was missing results for %s" % String(row["club_name"]))
		total_played += int(row["played"])
	if total_played != 60:
		failures.append("standings total played should be 60, got %d" % total_played)
	for index in range(standings.size() - 1):
		var current: Dictionary = standings[index]
		var next_row: Dictionary = standings[index + 1]
		if int(current["points"]) < int(next_row["points"]):
			failures.append("standings were not sorted by points")
		elif int(current["points"]) == int(next_row["points"]) and int(current["goal_difference"]) < int(next_row["goal_difference"]):
			failures.append("standings tiebreak by goal difference was wrong")

	var champion: Dictionary = SEASON_MANAGER.get_champion(final_season)
	if champion.is_empty() or int(champion["club"]) != int(standings[0]["club"]):
		failures.append("champion was not the top of the final standings")
	var reloaded: Dictionary = SEASON_MANAGER.load_season(TEST_SEASON_PATH)
	if not SEASON_MANAGER.is_season_complete(reloaded):
		failures.append("completed season did not persist")
	var reloaded_champion: Dictionary = SEASON_MANAGER.get_champion(reloaded)
	if reloaded_champion.is_empty() or int(reloaded_champion["club"]) != int(champion["club"]):
		failures.append("persisted champion changed after reload")


func _test_hub_ui(failures: Array[String]) -> void:
	SEASON_MANAGER.delete_save(TEST_HUB_PATH)
	var hub = HUB_SCENE.instantiate()
	hub.save_path = TEST_HUB_PATH
	hub.auto_change_scene = false
	root.add_child(hub)
	hub._ready()

	var start_button: Button = hub.find_child("StartSeasonButton", true, false)
	var count_4_button: Button = hub.find_child("ClubCount4Button", true, false)
	if start_button == null or count_4_button == null:
		failures.append("new season setup view did not render")
	else:
		count_4_button.pressed.emit()
		if hub.find_child("ClubChoice4Button", true, false) != null or hub.find_child("ClubChoice3Button", true, false) == null:
			failures.append("club count selector did not rebuild the club list")
		var club_1_button: Button = hub.find_child("ClubChoice1Button", true, false)
		if club_1_button == null:
			failures.append("club choice buttons were missing")
		else:
			club_1_button.pressed.emit()
			var refreshed_start: Button = hub.find_child("StartSeasonButton", true, false)
			if refreshed_start == null:
				failures.append("start season button disappeared after choosing a club")
			else:
				refreshed_start.pressed.emit()
				var created: Dictionary = SEASON_MANAGER.load_season(TEST_HUB_PATH)
				if created.is_empty() or int(created.get("club_count", 0)) != 4 or int(created.get("user_club", -1)) != 1:
					failures.append("start season did not use the chosen club count and club")
				var table: Control = hub.find_child("LeagueTablePanel", true, false)
				var play_button: Button = hub.find_child("PlayNextMatchButton", true, false)
				var upcoming: Control = hub.find_child("UpcomingSection", true, false)
				var recent: Control = hub.find_child("RecentResultsPanel", true, false)
				if table == null or play_button == null or upcoming == null or recent == null:
					failures.append("season hub sections were missing")
				else:
					var row_count := 0
					for position in range(1, 5):
						if hub.find_child("StandingsRow%d" % position, true, false) != null:
							row_count += 1
					if row_count != 4:
						failures.append("league table did not show all four clubs")
					if play_button.text != "Play Next Match":
						failures.append("play next match button had label %s" % play_button.text)
					play_button.pressed.emit()
					var with_active: Dictionary = SEASON_MANAGER.load_season(TEST_HUB_PATH)
					if int(with_active.get("active_fixture", -1)) < 0:
						failures.append("play next match did not set the active fixture")

					var resume_hub = HUB_SCENE.instantiate()
					resume_hub.save_path = TEST_HUB_PATH
					resume_hub.auto_change_scene = false
					root.add_child(resume_hub)
					resume_hub._ready()
					var resume_button: Button = resume_hub.find_child("PlayNextMatchButton", true, false)
					if resume_button == null or resume_button.text != "Resume Match":
						failures.append("reopened hub did not offer Resume Match")
					root.remove_child(resume_hub)
					resume_hub.free()

	var complete_hub = HUB_SCENE.instantiate()
	complete_hub.save_path = TEST_SEASON_PATH
	complete_hub.auto_change_scene = false
	root.add_child(complete_hub)
	complete_hub._ready()
	var champion_banner: Control = complete_hub.find_child("ChampionBanner", true, false)
	var new_season_button: Button = complete_hub.find_child("NewSeasonButton", true, false)
	var unexpected_play: Button = complete_hub.find_child("PlayNextMatchButton", true, false)
	if champion_banner == null:
		failures.append("completed season hub did not show the champion banner")
	if new_season_button == null:
		failures.append("completed season hub did not offer Start New Season")
	if unexpected_play != null:
		failures.append("completed season hub still offered Play Next Match")
	if new_season_button != null:
		new_season_button.pressed.emit()
		if complete_hub.find_child("StartSeasonButton", true, false) == null:
			failures.append("Start New Season did not open the new season setup")
	root.remove_child(complete_hub)
	complete_hub.free()
	root.remove_child(hub)
	hub.free()


func _test_match_pitch_integration(failures: Array[String]) -> void:
	SEASON_MANAGER.delete_save(SEASON_MANAGER.SAVE_PATH)
	var season: Dictionary = SEASON_MANAGER.create_season(4, 0, 2468)
	var info: Dictionary = SEASON_MANAGER.begin_next_user_match()
	if info.is_empty():
		failures.append("could not prepare a season match")
		return

	var fixture: Dictionary = info["fixture"]
	var fixture_index := int(info["fixture_index"])
	var clubs: Array = season["clubs"]
	var home_club: Dictionary = clubs[int(fixture["home"])]
	var away_club: Dictionary = clubs[int(fixture["away"])]
	var fixture_round := int(fixture["round"])

	var pitch = PITCH_SCENE.instantiate()
	root.add_child(pitch)
	pitch._ready()

	if pitch._setup_screen != null:
		failures.append("season match opened the quick-match setup screen")
	if not pitch._match_started or not pitch._season_mode:
		failures.append("season match did not start directly from the fixture")
	if pitch._player_nodes.size() != 22:
		failures.append("season match did not create 22 players")
	if pitch.match_hud == null:
		failures.append("season match did not create the HUD")
	else:
		var home_label: Label = pitch.match_hud.find_child("HomeLabel", true, false)
		var away_label: Label = pitch.match_hud.find_child("AwayLabel", true, false)
		if home_label == null or away_label == null or home_label.text != String(home_club["name"]) or away_label.text != String(away_club["name"]):
			failures.append("season clubs were not carried into the match HUD")
		var return_button: Button = pitch.match_hud.find_child("ReturnToSeasonButton", true, false)
		if return_button == null or not return_button.visible:
			failures.append("season match HUD did not expose Return to Season")

	if pitch.simulation == null:
		failures.append("season match did not create the simulator")
	else:
		pitch.simulation.home_score = 2
		pitch.simulation.away_score = 1
		pitch.simulation.match_finished.emit()
		if not pitch._season_result_recorded:
			failures.append("full time did not record the season result")
		var saved: Dictionary = SEASON_MANAGER.load_season(SEASON_MANAGER.SAVE_PATH)
		if int(saved.get("active_fixture", 0)) != -1:
			failures.append("active fixture was not cleared after the season match")
		var saved_fixtures: Array = saved.get("fixtures", [])
		if fixture_index < 0 or fixture_index >= saved_fixtures.size():
			failures.append("saved fixtures were missing the season match")
		else:
			var saved_fixture: Dictionary = saved_fixtures[fixture_index]
			if not bool(saved_fixture["played"]) or int(saved_fixture["home_goals"]) != 2 or int(saved_fixture["away_goals"]) != 1:
				failures.append("season match score was not saved")
			for other in saved_fixtures:
				if int(other["round"]) <= fixture_round and not bool(other["played"]):
					failures.append("background fixtures were not resolved after the season match")
					break
		var summary: Control = pitch.match_hud.find_child("FullTimeOverlay", true, false) if pitch.match_hud != null else null
		if summary == null or not summary.visible:
			failures.append("full-time summary did not appear after the season match")
		pitch.simulation.home_score = 5
		pitch.simulation.away_score = 0
		pitch.simulation.match_finished.emit()
		var saved_again: Dictionary = SEASON_MANAGER.load_season(SEASON_MANAGER.SAVE_PATH)
		var saved_again_fixtures: Array = saved_again.get("fixtures", [])
		if fixture_index >= 0 and fixture_index < saved_again_fixtures.size():
			var again: Dictionary = saved_again_fixtures[fixture_index]
			if int(again["home_goals"]) != 2 or int(again["away_goals"]) != 1:
				failures.append("repeated full-time signal overwrote the recorded result")

	root.remove_child(pitch)
	pitch.free()
	SEASON_MANAGER.delete_save(SEASON_MANAGER.SAVE_PATH)


func _cleanup() -> void:
	SEASON_MANAGER.delete_save(TEST_SEASON_PATH)
	SEASON_MANAGER.delete_save(TEST_HUB_PATH)
	SEASON_MANAGER.delete_save(SEASON_MANAGER.SAVE_PATH)
