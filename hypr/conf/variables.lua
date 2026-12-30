-- Shared variables. require() returns this table; other modules read fields.
local home = os.getenv("HOME")
return {
	mainMod = "SUPER",
	-- No explicit sync for kitty itself: on NVIDIA (620.85) it can leave kitty
	-- hung for a while after resume, with nvidia-drm logging "Failed to register
	-- auto-value-update ... sync FD semaphore surface". kitty.conf unsets it for
	-- programs started inside kitty. See NVIDIA/open-gpu-kernel-modules#1586.
	terminal = "env __NV_DISABLE_EXPLICIT_SYNC=1 kitty",
	fileManager = "nautilus",
	status_bar = "waybar",
	music_player = "strawberry",

	home = home,
	rofi_ui_dir = home .. "/.config/rofi/interface",
	hypr_dir = home .. "/.config/hypr",
}
