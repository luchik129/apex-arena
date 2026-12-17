--!nonstrict
-- Сетевые события. Input: клиент -> сервер (нажатия). Event: сервер -> клиенты (что происходит).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

function Net.Get(name)
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Remotes"
			folder.Parent = ReplicatedStorage
		end
		local e = folder:FindFirstChild(name)
		if not e then
			e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
		return e
	end
	return ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(name)
end

function Net.Now()
	return workspace:GetServerTimeNow()
end

return Net
