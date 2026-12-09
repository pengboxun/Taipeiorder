--!strict
-- Server creates the remotes; clients wait for them. One module, one place to see the whole API.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	events = { "SeenChars", "ProfileChanged" },
	functions = { "GetProfile", "Peek" },
}

local folder: Folder
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
	for _, n in NAMES.events do
		local e = Instance.new("RemoteEvent")
		e.Name = n
		e.Parent = folder
	end
	for _, n in NAMES.functions do
		local f = Instance.new("RemoteFunction")
		f.Name = n
		f.Parent = folder
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

return {
	SeenChars = folder:WaitForChild("SeenChars") :: RemoteEvent, -- client -> server: { "數", "字" }
	ProfileChanged = folder:WaitForChild("ProfileChanged") :: RemoteEvent, -- server -> client: profile
	GetProfile = folder:WaitForChild("GetProfile") :: RemoteFunction, -- client -> server: profile
	Peek = folder:WaitForChild("Peek") :: RemoteFunction, -- client -> server: char -> ok, reading?
}
