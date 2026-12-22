extends "res://base.gd"

var ad_view: AdView


func run_test() -> void:
	say("plugin %s, SDK %s" % [MobileAds.get_version(), MobileAds.get_platform_version()])
	var ready_listener := OnInitializationCompleteListener.new()
	ready_listener.on_initialization_complete = func(_status: InitializationStatus) -> void:
		say("initialized")
		load_banner()
	MobileAds.initialize(ready_listener)


func load_banner() -> void:
	if ad_view:
		ad_view.destroy()
	# Google's public test banner for iOS
	ad_view = AdView.new("ca-app-pub-3940256099942544/2934735716", AdSize.BANNER, AdPosition.BOTTOM)
	var listener := AdListener.new()
	listener.on_ad_loaded = func() -> void: say("BANNER LOADED")
	listener.on_ad_failed_to_load = func(error: LoadAdError) -> void: say("banner failed: " + error.message)
	ad_view.ad_listener = listener
	ad_view.load_ad(AdRequest.new())
	say("load_ad() called")
