-- Logical layout (post-scale, post-transform):
--
--    +---------<2880>------------+  +-<1440>-+
--    |                           |  |        |
--    |      Asus PG32UCDM        |  |        |
--   1620    (HDMI-A-1)           |  |        |
--    |                           |  |        |
--    +---------------------------+  |Samsung |
--                                   |S34CG50 |
--                                  3440(DP-2)|
--                                   |vertical|
--                                   |        |
--                                   +--------+
--
-- ASUS PG32UCDM: 4k 240hz
--
-- HDR is toggled at runtime by scripts/hdr-toggle.sh (`hdr_toggle` on PATH),
-- which writes on/off to the state file below and reloads. Both branches
-- spell out the full key set on purpose: Hyprland never resets a monitor key
-- you leave out, so an omitted cm/bitdepth keeps its last applied value for
-- the rest of the session.
local hdr_state = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state"))
	.. "/hypr/hdr"
local hdr_on = false
local f = io.open(hdr_state, "r")
if f then
	hdr_on = ((f:read("*l") or ""):match("^%s*(%S*)") == "on")
	f:close()
end

local dp3 = {
	output = "desc:ASUSTek COMPUTER INC PG32UCDM T6LMQV013076",
	mode = "3840x2160@240", -- over HDMI 2.1 (HDMI-A-1); on DP, 4k@240 needed DSC
	position = "0x0",
	scale = 1.33,
}

local color = hdr_on
		and {
			cm = "hdr",
			bitdepth = 10,
			sdrbrightness = 0.9,
			sdrsaturation = 1.7,
			sdr_max_luminance = 300,
			max_luminance = 600,
		}
	or {
		cm = "auto",
		bitdepth = 8,
		sdrbrightness = 1.0,
		sdrsaturation = 1.0,
	}

for k, val in pairs(color) do
	dp3[k] = val
end

hl.monitor(dp3)

-- Samsung S34CG50 ultrawide, physically mounted in portrait.
-- transform = 3 -> rotated 90 deg counter-clockwise (original right edge is up).
-- Panel is 3440x1440; rotated it occupies 1440x3440 logical pixels.
-- x = 2880 because the ASUS is 3840 / 1.33 = 2880 logical px wide.
-- Panel supports 100Hz; the auto-detected default was only 60Hz.
hl.monitor({
	output = "desc:Samsung Electric Company S34CG50 HNBL402213",
	mode = "3440x1440@100",
	position = "2880x-1045",
	scale = 1,
	transform = 3,
})

-- Dell secondary (disabled). Re-enable by uncommenting:
-- hl.monitor({ output = "HDMI-A-2", mode = "1920x1080@144", position = "-1080x-200", scale = 1, transform = 1 })

-- Bind workspaces to the ASUS
for i = 1, 5 do
	hl.workspace_rule({
		workspace = tostring(i),
		monitor = "desc:ASUSTek COMPUTER INC PG32UCDM T6LMQV013076",
		default = (i == 1) or nil,
	})
end

-- Bind workspaces to the vertical Samsung
for i = 6, 10 do
	hl.workspace_rule({
		workspace = tostring(i),
		monitor = "desc:Samsung Electric Company S34CG50 HNBL402213",
		default = (i == 6) or nil,
	})
end

-- Focus default workspace at login
hl.on("hyprland.start", function()
	hl.dispatch(hl.dsp.focus({ workspace = 1 }))
end)
