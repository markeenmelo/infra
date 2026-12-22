--!nonstrict
local EVENTS = 3
local HORIZON_MS = 36 * 3600000
local TITLE_CHARS = 32
local WEATHER_MAX_AGE_S = 3 * 3600
local WIDTH = 760
local DAY_FONT = noctalia.loadFont("fonts/fn-octahedron-v11.otf")
local TEXT_FONT = noctalia.loadFont("fonts/Poppins.ttf")

desktopWidget.setWantsSecondTicks(true)

local function glyphForCode(code, isDay)
	if code == 0 then
		return isDay and "weather-sun" or "weather-moon"
	elseif code == 1 or code == 2 then
		return isDay and "weather-cloud-sun" or "weather-moon-stars"
	elseif code >= 45 and code <= 48 then
		return "weather-cloud-haze"
	elseif (code >= 51 and code <= 67) or (code >= 80 and code <= 82) then
		return "weather-cloud-rain"
	elseif (code >= 71 and code <= 77) or (code >= 85 and code <= 86) then
		return "weather-cloud-snow"
	elseif code >= 95 and code <= 99 then
		return "weather-cloud-lightning"
	end
	return "weather-cloud"
end

local function shorten(title)
	title = title:gsub("%c", " ")
	local cut = utf8.offset(title, TITLE_CHARS + 1)
	return cut and cut <= #title and title:sub(1, cut - 1) .. "…" or title
end

local function spaced(text)
	if not utf8.len(text) then
		return text
	end
	local chars = {}
	for _, code in utf8.codes(text) do
		table.insert(chars, utf8.char(code))
	end
	return table.concat(chars, " ")
end

local function line(text, size, color, font)
	return ui.label({
		text = spaced(string.upper(text)),
		fontFamily = font or TEXT_FONT,
		fontSize = size,
		color = color or "on_surface",
		textAlign = "center",
		maxLines = 1,
		shadow = true,
	})
end

local function degrees(value)
	return string.format("%d°", math.floor(value + 0.5))
end

local function weather(now)
	local ok, data = pcall(function()
		return noctalia.json.decode(noctalia.readFile(noctalia.expandPath("~/.cache/noctalia/weather.json")))
	end)
	local snapshot = ok and type(data) == "table" and data.snapshot
	local current = type(snapshot) == "table" and snapshot.current
	local temp = type(current) == "table" and tonumber(current.temperature_c)
	local fetched = type(snapshot) == "table" and tonumber(snapshot.fetched_at)
	if not temp or not fetched or now / 1000 - fetched > WEATHER_MAX_AGE_S then
		return nil
	end
	local text, range = degrees(temp), nil
	local date = noctalia.formatTime("%Y-%m-%d")
	for _, day in ipairs(type(snapshot.forecast_days) == "table" and snapshot.forecast_days or {}) do
		if
			type(day) == "table"
			and day.date_iso == date
			and tonumber(day.temperature_max_c)
			and tonumber(day.temperature_min_c)
		then
			range = "↑" .. degrees(day.temperature_max_c) .. " ↓" .. degrees(day.temperature_min_c)
			break
		end
	end
	return ui.row({ gap = 8, align = "center" }, {
		ui.glyph({
			name = glyphForCode(tonumber(current.weather_code) or 3, current.is_day ~= false),
			color = "on_surface",
			size = 20,
		}),
		line(text, 19),
		range and line(range, 19, "on_surface_variant"),
	})
end

local function events(now)
	local list = {}
	for _, event in ipairs(noctalia.calendarEvents() or {}) do
		if event.endMs > now and event.startMs <= now + HORIZON_MS then
			table.insert(list, event)
		end
	end
	table.sort(list, function(a, b)
		if a.allDay ~= b.allDay then
			return not a.allDay
		end
		return a.startMs < b.startMs
	end)
	local today = noctalia.formatTime("%Y-%m-%d")
	local rows = {}
	for i = 1, math.min(EVENTS, #list) do
		local event = list[i]
		local start = math.floor(event.startMs / 1000)
		local when = event.allDay and "all day" or event.startMs <= now and "now" or noctalia.formatTime("%H:%M", start)
		if noctalia.formatTime("%Y-%m-%d", start) ~= today and event.startMs > now then
			when = noctalia.formatTime("%a ", start) .. when
		end
		local under_way = event.startMs <= now and not event.allDay
		table.insert(
			rows,
			line(when .. " " .. shorten(event.title or ""), 15, under_way and "on_surface" or "on_surface_variant")
		)
	end
	return rows
end

local shown = ""

function update()
	local minute = noctalia.formatTime("%Y-%m-%d %H:%M")
	if minute == shown then
		return
	end
	shown = minute
	local now = noctalia.nowMs()
	local items = {
		line(noctalia.formatTime("%A"), 64, "on_surface", DAY_FONT),
		line(noctalia.formatTime("%d %b %Y"), 19),
		line("- " .. noctalia.formatTime("%H:%M") .. " -", 19),
	}
	local forecast = weather(now)
	if forecast then
		table.insert(items, forecast)
	end
	local agenda = events(now)
	if #agenda > 0 then
		table.insert(items, ui.column({ gap = 4, paddingV = 8, align = "center" }, agenda))
	end
	desktopWidget.render(ui.column({ gap = 5, width = WIDTH, align = "center" }, items))
end

update()
