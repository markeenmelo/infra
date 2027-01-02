--!nonstrict
platform.setUpdateInterval(5000)
barWidget.setGlyph("coffee")
barWidget.setColor("on_surface")
barWidget.setVisible(false)

function update()
	platform.runAsync({ "systemd-inhibit", "--list", "--no-pager", "--no-legend" }, function(result)
		local list = "\n" .. (result.stdout or "")
		barWidget.setVisible(list:find("\npollen%-desktop%s[^\n]*%sidle%s+Caffeine%s") ~= nil)
	end)
end

function onClick()
	platform.runAsync({ "pollen-msg", "caffeine-disable" }, update)
end
