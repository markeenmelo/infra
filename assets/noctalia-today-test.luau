local NOW = 1797900000000
local MINUTE = "2026-12-22 21:00"
local rendered, renders = nil, 0
local cache = {
	snapshot = {
		fetched_at = NOW / 1000 - 600,
		current = { temperature_c = -3.4, weather_code = 71, is_day = true },
		forecast_days = {
			{ date_iso = "2026-12-21", temperature_max_c = 9, temperature_min_c = 8 },
			{ date_iso = "2026-12-22", temperature_max_c = -0.6, temperature_min_c = -7.2 },
		},
	},
}
local readFile = function()
	return "cache"
end
local calendar = {
	{ title = "Holiday", allDay = true, startMs = NOW - 20 * 3600000, endMs = NOW + 4 * 3600000 },
	{ title = "Later", startMs = NOW + 3 * 3600000, endMs = NOW + 4 * 3600000 },
	{ title = "Standup", startMs = NOW - 600000, endMs = NOW + 600000 },
	{ title = "Tomorrow thing", startMs = NOW + 20 * 3600000, endMs = NOW + 21 * 3600000 },
	{ title = "Too far", startMs = NOW + 40 * 3600000, endMs = NOW + 41 * 3600000 },
	{ title = "Past", startMs = NOW - 7200000, endMs = NOW - 3600000 },
}

noctalia = {
	nowMs = function()
		return NOW
	end,
	readFile = function(path)
		return readFile(path)
	end,
	expandPath = function(path)
		return path
	end,
	json = {
		decode = function(raw)
			assert(raw == "cache", "decoded something else")
			return cache
		end,
	},
	formatTime = function(format, t)
		if format == "%Y-%m-%d %H:%M" then
			return MINUTE
		elseif format == "%Y-%m-%d" then
			return (t and t > 1797950000) and "2026-12-23" or "2026-12-22"
		elseif format == "%a " then
			return "Wed "
		end
		return format
	end,
	calendarEvents = function()
		return calendar
	end,
}
desktopWidget = {
	setWantsSecondTicks = function() end,
	render = function(node)
		rendered = node
		renders += 1
	end,
}
ui = {
	label = function(t)
		return { kind = "label", text = t.text }
	end,
	box = function(t)
		return { kind = "box", fill = t.fill }
	end,
	glyph = function(t)
		return { kind = "glyph", name = t.name }
	end,
	row = function(_, children)
		return { kind = "row", children = children }
	end,
	column = function(_, children)
		return { kind = "column", children = children }
	end,
}

-- WIDGET

local function nextMinute(minute)
	MINUTE = minute
	update()
	return rendered.children
end

local function agenda(c)
	local out = {}
	for _, row in ipairs(c[#c].kind == "column" and c[#c].children or {}) do
		local text = row.children[2].children
		table.insert(out, text[2].text .. "  " .. text[1].text .. " " .. row.children[1].fill)
	end
	return out
end

local c = rendered.children
assert(renders == 1, "renders " .. renders)
assert(c[1].text == "%A %D %B" and c[2].text == "%H:%M")
assert(c[3].kind == "row" and c[3].children[1].name == "weather-cloud-snow", "glyph")
assert(c[3].children[2].text == "-3°", "temperature: " .. c[3].children[2].text)
assert(c[3].children[3].text == "↑-1°  ↓-7°", "range: " .. c[3].children[3].text)
local a = agenda(c)
assert(#c == 4 and #a == 3, "items " .. #c .. " events " .. #a)
assert(a[1] == "now  Standup primary", a[1])
assert(a[2] == "%H:%M  Later outline_variant", a[2])
assert(a[3] == "Wed %H:%M  Tomorrow thing outline_variant", a[3])

update()
assert(renders == 1, "the same minute rendered again")

cache.snapshot.forecast_days[2].date_iso = "2026-12-20"
c = nextMinute("2026-12-22 21:01")
assert(renders == 2, "a new minute did not render")
assert(c[3].children[3] == nil, "a high and low from another day")

cache.snapshot.fetched_at = NOW / 1000 - 4 * 3600
c = nextMinute("2026-12-22 21:02")
assert(#c == 3 and c[3].kind == "column", "stale weather shown")

readFile = function()
	error("no such file")
end
c = nextMinute("2026-12-22 21:03")
assert(c[2].text == "%H:%M" and c[3].kind == "column", "a missing cache stopped the widget")

calendar = {
	{ title = "Birthday", allDay = true, startMs = NOW - 20 * 3600000, endMs = NOW + 4 * 3600000 },
	{ title = "Holiday", allDay = true, startMs = NOW - 20 * 3600000, endMs = NOW + 4 * 3600000 },
	{ title = "Trip", allDay = true, startMs = NOW - 40 * 3600000, endMs = NOW + 30 * 3600000 },
	{ title = "Meeting", startMs = NOW + 1200000, endMs = NOW + 3600000 },
}
c = nextMinute("2026-12-22 21:04")
assert(agenda(c)[1] == "%H:%M  Meeting outline_variant", "an all-day event crowded out a meeting: " .. agenda(c)[1])
assert(agenda(c)[2] == "all day  Trip outline_variant", "an all-day event took the accent: " .. agenda(c)[2])

calendar = {}
c = nextMinute("2026-12-22 21:05")
assert(#c == 2, "an empty agenda left a block")
print("ok")
