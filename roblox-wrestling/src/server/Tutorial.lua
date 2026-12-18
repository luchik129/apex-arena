--!nonstrict
-- Обучение для нового игрока: короткие шаги «сделай одно действие», бот подыгрывает.
-- За 2–3 минуты игрок сам делает тейкдаун, катает сверху, переворачивает на спину,
-- останавливает проход, финтит и выходит снизу — и сразу начинается настоящий матч.
--
-- В тексте шагов {S} {A} {H} {MOVE} — клиент подставит свои названия кнопок
-- (ПК: SPACE / Q / E / WASD, телефон: DOWN / MOVE / HANDS / левый стик).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Tutorial = {}

local function now()
	return workspace:GetServerTimeNow()
end

-- шаги лежат в Shared, чтобы клиент рисовал карточку прямо по атрибуту TutStep
Tutorial.Steps = require(Shared:WaitForChild("TutorialSteps"))

function Tutorial.Install(Match)
	function Match:TutPlayer()
		return self.tut and self.tut.w
	end

	function Match:TutStart(w)
		if not w or not self:BotWrestler() or self:HumanCount() ~= 1 then
			return
		end
		self.tut = { w = w, step = 0, flags = {} }
		self.botLevel = 1
		self:NewMatch()
		self:TutSetStep(1)
	end

	function Match:TutStop(finished)
		local tut = self.tut
		if not tut then
			return
		end
		self.tut = nil
		if tut.w and tut.w.player then
			pcall(function()
				tut.w.player:SetAttribute("TutDone", true)
			end)
		end
		self.folder:SetAttribute("TutStep", 0)
		self:Broadcast({ type = "Tut", step = 0, finished = finished == true })
		if self.onTutStop then
			-- мультиплеер: Game вернёт игрока в лобби
			return self.onTutStop(self, finished == true)
		end
		self:NewMatch()
	end

	function Match:TutSetStep(i)
		local tut = self.tut
		if not tut then
			return
		end
		tut.step = i
		tut.stepT = now()
		tut.flags = {}
		tut.badSince = nil
		local s = Tutorial.Steps[i]
		self.folder:SetAttribute("TutStep", i)
		self:Broadcast({ type = "Tut", step = i, n = #Tutorial.Steps, id = s.id, title = s.title, text = s.text, slot = s.slot })
		if s.id == "done" then
			self:After(now() + 4.5, function()
				if self.tut == tut then
					self:TutStop(true)
				end
			end, true)
		end
	end

	-- шаг сделан: «NICE!», пауза и следующий шаг (иногда с перестановкой борцов)
	function Match:TutNext(setup)
		local tut = self.tut
		if not tut or tut.advancing then
			return
		end
		tut.advancing = true
		local nextI = tut.step + 1
		local function go()
			if self.tut ~= tut then
				return
			end
			tut.advancing = false
			self:TutSetStep(nextI)
		end
		if setup then
			-- чуть позже: даём серверу закончить текущий исход (например, начало захвата головы)
			self:After(now() + 0.05, function()
				if self.tut ~= tut then
					return
				end
				self:Stop("Stop", "NICE!", 1.0, function()
					setup()
					go()
				end)
			end, true)
		else
			self:Fx("NICE!", tut.w, "score")
			self:After(now() + 0.6, go, true)
		end
	end

	function Match:TutEvent(kind, w, what)
		local tut = self.tut
		if not tut or tut.advancing then
			return
		end
		local s = Tutorial.Steps[tut.step]
		if not s then
			return
		end
		local me = tut.w
		local bot = self:Other(me)
		if kind == "award" then
			if s.id == "drive" and w == me and what == "TD" then
				return self:TutNext()
			elseif s.id == "turn" and w == me and what == "NF" then
				return self:TutNext(function()
					self:StartNeutral()
				end)
			elseif s.id == "bottom" and w == me and (what == "E" or what == "R") then
				return self:TutNext()
			end
		elseif kind == "fall" then
			if s.id == "turn" and w == me then
				return self:TutNext(function()
					self:StartNeutral()
				end)
			end
			return self:TutRetry()
		elseif kind == "defended" then
			if s.id == "defend" and w == me then
				return self:TutNext(function()
					self:StartNeutral()
				end)
			end
		elseif kind == "bit" then
			if s.id == "fake" and w == me then
				tut.flags.bit = now()
			end
		end
		local _ = bot
	end

	-- вернуть на исходную для текущего шага
	function Match:TutRetry()
		local tut = self.tut
		if not tut or tut.advancing then
			return
		end
		local s = Tutorial.Steps[tut.step]
		local me = tut.w
		local bot = self:Other(me)
		tut.advancing = true
		self:Stop("Stop", "TRY AGAIN", 1.0, function()
			if self.tut ~= tut then
				return
			end
			tut.advancing = false
			if s.where == "Top" then
				self:StartRefPosition(me)
			elseif s.where == "Bottom" then
				self:StartRefPosition(bot)
			else
				if s.id == "drive" then
					tut.step = tut.step - 1 -- снова «проход»
				end
				self:StartNeutral()
			end
			self:TutSetStep(tut.step)
		end)
	end

	-- проверка шагов и «возврат», если что-то пошло не так (раз в кадр)
	function Match:TutUpdate(t)
		local tut = self.tut
		if not tut or tut.advancing then
			return
		end
		local s = Tutorial.Steps[tut.step]
		if not s or s.id == "done" then
			return
		end
		local me = tut.w
		local bot = self:Other(me)
		if not me or not bot then
			return
		end
		local st = self.st
		local state = self.state
		if s.id == "move" then
			if state == "Neutral" then
				local d = (me.root.Position - bot.root.Position)
				if Vector3.new(d.X, 0, d.Z).Magnitude < Config.Hands.TieRange - 0.2 then
					return self:TutNext()
				end
			end
		elseif s.id == "tie" then
			if state == "Neutral" and me.grip == "Collar" then
				return self:TutNext()
			end
		elseif s.id == "shoot" then
			if state == "Leg" and st.o == me then
				return self:TutNext()
			end
		elseif s.id == "ride" then
			if state == "Mat" and st.o == me and st.sub == "Flat" then
				return self:TutNext()
			end
		elseif s.id == "turn" then
			if state == "Exposure" and st.o == me and st.nfT0 and t - st.nfT0 > 2.2 then
				return self:TutNext(function()
					self:StartNeutral()
				end)
			end
		elseif s.id == "fake" then
			if tut.flags.bit and state == "Leg" and st.o == me then
				return self:TutNext(function()
					self:StartRefPosition(bot)
				end)
			end
		end

		-- где мы должны быть, и не ушли ли «не туда»
		local ok
		if state == "Stopped" or state == "Trans" or state == "Choice" then
			ok = true
		elseif s.where == "Neutral" then
			ok = (state == "Neutral")
				or (s.id == "shoot" and state == "Leg")
				or (s.id == "fake" and state == "Leg" and st.o == me)
		elseif s.where == "Leg" then
			ok = (state == "Leg" and st.o == me) or (state == "Mat" and st.o == me)
		elseif s.where == "Top" then
			ok = (state == "Mat" or state == "Exposure") and st.o == me
		elseif s.where == "Bottom" then
			ok = (state == "Mat" and st.d == me)
		end
		if ok then
			tut.badSince = nil
			return
		end
		tut.badSince = tut.badSince or t
		if t - tut.badSince < 2.2 then
			return
		end
		tut.badSince = nil
		self:TutRetry()
	end
end

return Tutorial
