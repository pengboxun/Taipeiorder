--!strict
-- Per-word audio (docs/PROGRESSION.md: tap-to-hear from minute one, pre-recorded Taiwan Mandarin).
-- No clips are uploaded yet: CLIPS maps a word to an asset id ("rbxassetid://..."). Until a word has a
-- clip, the speaker button is silent (Audio.play returns false).
-- Before recording: check Roblox's audio upload limits, cost, moderation and licensing (unverified).

local SoundService = game:GetService("SoundService")

local Audio = {}

local CLIPS: { [string]: string } = {
	-- ["一杯"] = "rbxassetid://0",
}

function Audio.has(w: string): boolean
	return CLIPS[w] ~= nil
end

function Audio.play(w: string): boolean
	local id = CLIPS[w]
	if not id then
		return false
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = 0.8
	s.Parent = SoundService
	s.Ended:Connect(function()
		s:Destroy()
	end)
	s:Play()
	return true
end

return Audio
