--!nonstrict
-- Персонажи — готовые R15-риги из assets/rigs (Humanoid + Animator + Motor6D):
--   StarterPlayer/StarterCharacter — игроки (Roblox сам клонирует при спавне),
--   ReplicatedStorage/Rigs/Wrestler — бот (клонируем здесь).
-- Физику двигает только невидимый HumanoidRootPart; части тела массы не имеют и ни с чем
-- не сталкиваются (CanCollide = false), поэтому никакого «взрыва» коллизий при сближении.
-- Позу частей на каждом клиенте ставит Body (Motor6D.Transform) или Animator.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterFactory = {}

CharacterFactory.Group = "Wrestler"

function CharacterFactory.SetupCollisionGroups()
	local G = CharacterFactory.Group
	pcall(function()
		PhysicsService:RegisterCollisionGroup(G)
	end)
	-- борцы не толкают друг друга физикой: дистанцию держит логика матча
	PhysicsService:CollisionGroupSetCollidable(G, G, false)
end

-- Все детали персонажа — в группу борцов; тело (кроме корня) — без столкновений и массы
function CharacterFactory.Prepare(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CollisionGroup = CharacterFactory.Group
			if d ~= root then
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.Massless = true
			end
		end
	end
	return model
end

function CharacterFactory.Template()
	local rigs = ReplicatedStorage:WaitForChild("Rigs", 30)
	return rigs and rigs:WaitForChild("Wrestler", 30)
end

function CharacterFactory.Make(name)
	local model = CharacterFactory.Template():Clone()
	model.Name = name or "Wrestler"
	-- боту не нужны табличка игрока и «вызов на схватку»
	local root = model:FindFirstChild("HumanoidRootPart")
	local prompt = root and root:FindFirstChild("ChallengePrompt")
	if prompt then
		prompt:Destroy()
	end
	return CharacterFactory.Prepare(model)
end

return CharacterFactory
