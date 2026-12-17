--!nonstrict
-- Физический «персонаж» — невидимая капсула (корень + Humanoid).
-- Видимое блочное тело рисует каждый клиент сам (src/client/Visuals.lua),
-- поэтому никакие анимации Roblox, R6/R15 или аватары не мешают.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local CharacterFactory = {}

local GROUP = "Wrestler"

function CharacterFactory.SetupCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(GROUP)
	end)
	-- борцы не толкают друг друга физикой: дистанцию держит наш контроллер
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
end

function CharacterFactory.Make(name)
	local C = Config.Character
	local model = Instance.new("Model")
	model.Name = name or "Wrestler"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = C.RootSize
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.CollisionGroup = GROUP
	root.CFrame = CFrame.new(0, C.GroundOffset, 0)
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1, 1, 1)
	head.Transparency = 1
	head.CanCollide = false
	head.CanTouch = false
	head.CanQuery = false
	head.Massless = true
	head.CollisionGroup = GROUP
	head.CFrame = root.CFrame * CFrame.new(0, 1.6, 0)
	head.Parent = model

	local neck = Instance.new("Motor6D")
	neck.Name = "Neck"
	neck.Part0 = root
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 1.6, 0)
	neck.Parent = root

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15
	hum.HipHeight = C.HipHeight
	hum.WalkSpeed = 0
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.AutoRotate = false
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.MaxHealth = 1e6
	hum.Health = 1e6
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model

	model.PrimaryPart = root
	return model
end

return CharacterFactory
