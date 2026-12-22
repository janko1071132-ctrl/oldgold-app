-- Clicks the button with the given label in OldGold's window: osascript click.applescript "Open Claude"
on run {target}
	tell application "System Events" to tell process "OldGold"
		set frontmost to true
		repeat with element in (entire contents of window 1)
			try
				if role of element is in {"AXButton", "AXRadioButton"} and (description of element is target or title of element is target) then
					click element
					return "clicked " & target
				end if
			end try
		end repeat
	end tell
	error "no button " & target
end run
