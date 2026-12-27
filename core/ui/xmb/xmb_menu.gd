extends RefCounted
class_name XmbMenu

## Creates the entries of the XMB
##
## Only the games and the exit entry do something. The other entries are examples
## that show how the interface looks until their functionality exists.

## Position of the "Game" category
const GAME_CATEGORY := 6


## Returns all categories in the order in which they are displayed
static func create_categories(games: Array[XmbEntry], exit: Callable) -> Array[XmbEntry]:
	var exit_entry := XmbEntry.create("Exit OpenXMBUI", &"power")
	exit_entry.action = exit
	return [
		_category("Users", &"users", 2, [
			exit_entry,
			XmbEntry.create("Create New User", &"user_add"),
			XmbEntry.create("User", &"user"),
		]),
		_category("Settings", &"settings", 1, _create_settings()),
		_category("Photo", &"photo", 1, [
			XmbEntry.create("Search for Media Servers", &"search"),
			XmbEntry.create("Pictures", &"folder", "3 folders", [
				XmbEntry.create("Holidays", &"album", "24 images"),
				XmbEntry.create("Screenshots", &"album", "112 images"),
				XmbEntry.create("Wallpapers", &"album", "18 images"),
			]),
			XmbEntry.create("Playlists", &"playlist"),
		]),
		_category("Music", &"music", 0, [
			XmbEntry.create("Search for Media Servers", &"search"),
			XmbEntry.create("Playlists", &"playlist", "", [
				XmbEntry.create("Favorites", &"playlist", "40 tracks"),
				XmbEntry.create("Recently Added", &"playlist", "25 tracks"),
			]),
			XmbEntry.create("Albums", &"album"),
		]),
		_category("Video", &"video", 1, [
			XmbEntry.create("Search for Media Servers", &"search"),
			XmbEntry.create("Videos", &"folder", "", [
				XmbEntry.create("Recordings", &"folder", "6 videos"),
				XmbEntry.create("Trailers", &"folder", "4 videos"),
			]),
			XmbEntry.create("Disc Player", &"disc"),
		]),
		_category("TV/Video Services", &"tv", 0, [
			XmbEntry.create("Live TV", &"tv"),
			XmbEntry.create("My Channels", &"app"),
		]),
		_category("Game", &"game", 1, _create_games(games)),
		_category("Network", &"network", 2, [
			XmbEntry.create("Online Instruction Manuals", &"manual"),
			XmbEntry.create("Remote Play", &"remote"),
			XmbEntry.create("Internet Browser", &"globe"),
			XmbEntry.create("Internet Search", &"search"),
			XmbEntry.create("Download Management", &"download"),
		]),
		_category("Online", &"online", 1, [
			XmbEntry.create("Account Management", &"user"),
			XmbEntry.create("Trophy Collection", &"trophy", "", [
				XmbEntry.create("All Games", &"trophy", "0%"),
				XmbEntry.create("Recently Earned", &"trophy"),
			]),
			XmbEntry.create("Cloud Storage", &"cloud"),
		]),
		_category("Friends", &"friends", 2, [
			XmbEntry.create("Add a Friend", &"user_add"),
			XmbEntry.create("Players Met", &"user"),
			XmbEntry.create("Message Box", &"message", "No new messages", [
				XmbEntry.create("Inbox", &"message"),
				XmbEntry.create("Sent Messages", &"message"),
			]),
			XmbEntry.create("Start New Chat", &"chat"),
		]),
	]


static func _category(title: String, icon: StringName, default_index: int, children: Array[XmbEntry]) -> XmbEntry:
	var entry := XmbEntry.create(title, icon, "", children)
	entry.default_index = default_index
	return entry


static func _create_games(games: Array[XmbEntry]) -> Array[XmbEntry]:
	var entries: Array[XmbEntry] = [XmbEntry.create("Saved Data Utility", &"folder")]
	if games.is_empty():
		entries.append(XmbEntry.create("There are no games.", &"gamepad_item"))
	entries.append_array(games)
	return entries


static func _create_settings() -> Array[XmbEntry]:
	return [
		XmbEntry.create("System Update", &"update", "Updates the system software."),
		_settings("Game Settings", &"gamepad_item", "Adjusts settings for games.", [
			_setting("Launch Games Automatically", "Starts a disc as soon as it is inserted.", "Off"),
			_setting("Controller Rumble", "Turns controller vibration on or off.", "On"),
		]),
		_settings("Video Settings", &"video", "Adjusts settings for video playback.", [
			_setting("Subtitle Language", "Sets the preferred language of subtitles.", "English"),
			_setting("Upscaler", "Sets how video is enlarged to fill the screen.", "Normal"),
		]),
		_settings("Music Settings", &"music", "Adjusts settings for music playback.", [
			_setting("Output Frequency", "Sets the sample rate of music.", "48 kHz"),
			_setting("Bit Mapping", "Applies noise shaping to music.", "Off"),
		]),
		_settings("Chat Settings", &"chat", "Adjusts settings for voice and video chat.", [
			_setting("Voice Changer", "Changes how your voice sounds to others.", "Off"),
			_setting("Microphone Level", "Sets the volume of the microphone.", "3"),
		]),
		_settings("System Settings", &"system", "Adjusts settings for this system.", [
			_setting("Automatic Update", "Starts the system automatically to download game updates, back up saved data to online storage and check for new versions of the system software.", "Off"),
			_setting("System Name", "Sets the name that other devices on the network see.", "OpenXMBUI"),
			_setting("System Language", "Sets the language of the user interface.", "English (United States)"),
			_setting("Character Set", "Sets the character set for text files."),
			_setting("Dictionary Type", "Sets the dictionary of the on-screen keyboard.", "English (UK)"),
			_setting("Add/Edit Term", "Adds terms to the dictionary or edits them."),
			_setting("Delete Predictive Text Dictionary", "Deletes all learned terms."),
			_setting("Notification Messages", "Shows or hides messages from the system.", "Display"),
			_setting("System Information", "Shows information about this system."),
		]),
		_settings("Theme Settings", &"theme", "Adjusts the look of the menu.", [
			_setting("Theme", "Sets the icons and background of the menu.", "Original"),
			_setting("Color", "Sets the color of the background.", "Monthly"),
		]),
		_settings("Date and Time Settings", &"clock", "Adjusts the date, the time and their format.", [
			_setting("Date Format", "Sets the order of day, month and year.", "DD/MM/YYYY"),
			_setting("Time Format", "Sets the format of the clock.", "24-Hour Clock"),
		]),
		_settings("Power Save Settings", &"power_save", "Adjusts settings that save power.", [
			_setting("System Auto-Off", "Turns the system off when it is not in use.", "2 Hours"),
		]),
		_settings("Accessory Settings", &"accessory", "Adjusts settings for controllers and accessories.", [
			_setting("Manage Bluetooth Devices", "Registers and removes wireless devices."),
		]),
		_settings("Printer Settings", &"printer", "Adjusts settings for printers.", [
			_setting("Printer Selection", "Sets the printer to use.", "None"),
		]),
		_settings("Display Settings", &"display", "Adjusts settings for video output.", [
			_setting("Video Output Settings", "Sets the resolution of the display."),
		]),
		_settings("Sound Settings", &"sound", "Adjusts settings for audio output.", [
			_setting("Key Tone", "Plays sounds while the menu is used.", "On"),
		]),
		_settings("Security Settings", &"security", "Adjusts passwords and parental controls.", [
			_setting("Change Password", "Changes the system password."),
		]),
		_settings("Network Settings", &"network", "Adjusts settings for network connections.", [
			_setting("Internet Connection", "Turns the network connection on or off.", "Enabled"),
		]),
	]


static func _settings(title: String, icon: StringName, subtitle: String, children: Array[XmbEntry]) -> XmbEntry:
	var entry := XmbEntry.create(title, icon, subtitle, children)
	entry.badge = &"setting"
	return entry


static func _setting(title: String, subtitle: String, value := "") -> XmbEntry:
	var entry := XmbEntry.create(title, &"setting", subtitle)
	entry.value = value
	return entry
