extends GdUnitTestSuite
## Verifies the boot scene actually loads, builds its interface and reports a
## healthy foundation. Phase 0 acceptance requires the boot scene to launch, so
## that is asserted here rather than only checked by eye.

const BOOT_SCENE: String = "res://src/scenes/boot/boot.tscn"


func test_boot_scene_resource_exists() -> void:
	assert_bool(ResourceLoader.exists(BOOT_SCENE)).is_true()


func test_boot_scene_instantiates_and_populates_labels() -> void:
	var runner: GdUnitSceneRunner = scene_runner(BOOT_SCENE)
	await runner.simulate_frames(2)

	var scene: Node = runner.scene()
	var title: Label = scene.get_node("%TitleLabel")
	var version: Label = scene.get_node("%VersionLabel")
	var status: Label = scene.get_node("%StatusLabel")

	assert_str(title.text).is_equal("THE DESCENT")
	assert_str(version.text).contains(GameVersion.BUILD)
	assert_str(status.text).is_not_empty()


func test_boot_checks_all_report_ok() -> void:
	# A failing check means an autoload or a nonnegotiable project setting
	# regressed, which must not reach a build.
	var runner: GdUnitSceneRunner = scene_runner(BOOT_SCENE)
	await runner.simulate_frames(2)

	var status: Label = runner.scene().get_node("%StatusLabel")
	(
		assert_str(status.text)
		. override_failure_message("a boot check failed:\n%s" % status.text)
		. not_contains("[!!]")
	)


func test_boot_scene_background_is_black() -> void:
	# Unlit space must read as black. A lit background would undermine the
	# darkness rule before any gameplay lighting exists.
	var runner: GdUnitSceneRunner = scene_runner(BOOT_SCENE)
	await runner.simulate_frames(2)

	var background: ColorRect = runner.scene().get_node("Background")
	assert_float(background.color.r).is_equal_approx(0.0, 0.001)
	assert_float(background.color.g).is_equal_approx(0.0, 0.001)
	assert_float(background.color.b).is_equal_approx(0.0, 0.001)
