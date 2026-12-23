--!nonstrict
noctalia.setUpdateInterval(5000)
barWidget.setGlyph("coffee")
barWidget.setColor("on_surface")
barWidget.setVisible(false)

function update()
	noctalia.runAsync({ "systemd-inhibit", "--list", "--no-pager", "--no-legend" }, function(result)
		local list = "\n" .. (result.stdout or "")
		barWidget.setVisible(list:find("\nnoctalia%s[^\n]*%sidle%s+Caffeine%s") ~= nil)
	end)
end

function onClick()
	noctalia.runAsync({ "noctalia", "msg", "caffeine-disable" }, update)
end
