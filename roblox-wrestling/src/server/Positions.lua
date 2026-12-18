--!nonstrict
-- Позиционная борьба: клинч за ноги (Leg), захват головы (Front), партер (Mat),
-- соперник на спине (Exposure), а также переходы между ними (тейкдаун, бросок, выход,
-- переворот, возврат на ковёр).
--
-- В каждой позиции есть счётчик m (0..1): чем больше — тем лучше атакующему/верхнему (o).
-- Удержания (зажатые кнопки) двигают m каждую секунду, нажатия в правильный момент
-- (по «качанию» корпуса — sway) двигают его рывком. Всё тратит выносливость.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Context = require(Shared:WaitForChild("Context"))

local Positions = {}

local function now()
	return workspace:GetServerTimeNow()
end

local function groundOf(w)
	local p = w.root.Position
	return Vector3.new(p.X, p.Y - Config.Character.GroundOffset, p.Z)
end

local function costKey(a)
	if a == "Switch" then
		return "Switch_"
	end
	return a
end

-- Короткие подписи действий для ленты событий
local LABEL = {
	Chain = "CHAIN", Whizzer = "WHIZZER", SpinBehind = "GO BEHIND", ReShot = "RE-SHOT", ClearHead = "CLEAR HEAD",
	StandUp = "STAND UP", SitOut = "SIT-OUT", TurnIn = "TURN IN", Switch = "SWITCH", Granby = "GRANBY",
	HandControl = "HAND CONTROL", CutHands = "CUT HANDS", Breakdown = "BREAKDOWN", HalfNelson = "HALF NELSON",
	Cradle = "CRADLE", MatReturn = "MAT RETURN", Tilt = "TILT", Cut = "CUT", HipHeist = "HIP HEIST", Release = "LET GO",
}
Positions.Label = LABEL

-- приёмы без тайминга (отпустить, отпустить снизу) — их ползунок не судит
local JUDGE_FREE = { Release = true, Cut = true }

function Positions.Install(Match)
	--------------------------------------------------------------------------------------
	-- Якоря и расстановка
	--------------------------------------------------------------------------------------
	function Match:LegAnchor(att, def)
		local a, d = groundOf(att), groundOf(def)
		local dir = Vector3.new(d.X - a.X, 0, d.Z - a.Z)
		if dir.Magnitude < 0.05 then
			local lv = att.root.CFrame.LookVector
			dir = Vector3.new(lv.X, 0, lv.Z)
		end
		return CFrame.lookAt(a, a + dir.Unit)
	end

	-- якорь «захвата головы» — у того, кого держат (он внизу), лицом к держащему
	function Match:FrontAnchorFrom(under, top)
		return self:LegAnchor(under, top)
	end

	function Match:MatTopCF(anchor)
		return anchor * CFrame.new(Moves.MatOffset[1], 0, -Moves.MatOffset[2])
	end

	local function prep(self, ws)
		for _, w in ipairs(ws) do
			self:ClearNeutral(w)
			w.cd = 0
		end
	end

	--------------------------------------------------------------------------------------
	-- Старт позиций
	--------------------------------------------------------------------------------------
	function Match:StartLeg(o, d, kind, m, anchor)
		prep(self, { o, d })
		local dist = Moves.Shots[kind].contactDist
		self:Place(o, anchor)
		self:Place(d, anchor * CFrame.new(0, 0, -dist) * CFrame.Angles(0, math.pi, 0))
		self:SetState("Leg", { o = o, d = d, kind = kind, m = m, anchor = anchor, tStart = now() }, { blend = 0.12 })
	end

	function Match:StartFront(o, d, m, anchor, how)
		prep(self, { o, d })
		self:Place(d, anchor)
		self:Place(o, anchor * CFrame.new(0, 0, -Moves.FrontDist) * CFrame.Angles(0, math.pi, 0))
		self:SetState("Front", { o = o, d = d, m = m, anchor = anchor, tStart = now() }, { blend = 0.18, how = how })
	end

	function Match:StartMat(o, d, anchor, sub, m, trans)
		prep(self, { o, d })
		self:Place(d, anchor)
		self:Place(o, self:MatTopCF(anchor))
		local t = now()
		self:SetState("Mat", {
			o = o, d = d, anchor = anchor, sub = sub, m = m,
			lastO = t, lastD = t, build = 0, cradleUntil = 0, tiltUntil = 0,
			lockUntil = trans and trans.lock and (t + trans.lock) or 0,
		}, trans or { blend = 0.3 })
	end

	function Match:StartExposure(o, d, anchor, ang, kind, trans)
		prep(self, { o, d })
		self:Place(d, anchor)
		self:Place(o, self:MatTopCF(anchor))
		local t = now()
		self:SetState("Exposure", {
			o = o, d = d, anchor = anchor, m = ang, kind = kind, tStart = t,
			lockUntil = trans and trans.lock and (t + trans.lock) or (t + 0.3),
		}, trans or { blend = 0.35 })
		self:Fx(kind == "Cradle" and "CRADLE LOCKED" or "BACK EXPOSED", o, "danger")
	end

	function Match:SetSub(sub, move, extra)
		local st = self.st
		st.sub = sub
		local p = { type = "Sub", sub = sub, move = move, t0 = now() }
		if extra then
			for k, v in pairs(extra) do
				p[k] = v
			end
		end
		self:Broadcast(p)
		for _, w in pairs(self.slots) do
			if w and w.bot then
				w.bot:OnState(self.state, st)
			end
		end
		self:SliderRebuild("both")
		self:Publish(true)
	end

	-- Переход-связка (тейкдаун): оба заморожены, по окончании — next()
	function Match:PlaySeq(seqName, A, D, anchor, nextFn)
		local s = Moves.Sequences[seqName]
		local t = now()
		self:SetState("Trans", { o = A, d = D, anchor = anchor }, { seq = seqName, A = A.model, D = D.model })
		self:After(t + s.dur, function()
			nextFn(s)
		end)
	end

	--------------------------------------------------------------------------------------
	-- Исходы
	--------------------------------------------------------------------------------------
	function Match:Takedown(o, d, kind, blastAllowed)
		local fin = Moves.Finish[kind]
		local st = self.st
		local anchor = st.anchor
		if fin.blast and blastAllowed then
			local b = fin.blast
			local dist = Moves.Shots[kind].contactDist
			-- соперник летит назад и падает на спину; голова — дальше от атакующего
			local landing = anchor * CFrame.new(0, 0, -(dist + 1.1))
			if not self:InBounds(landing.Position, -0.5) then
				landing = anchor * CFrame.new(0, 0, -(dist + 0.3))
			end
			self:Fx(b.label, o, "shot")
			self:Award(o, Config.Scoring.Takedown, "TD")
			self:StartExposure(o, d, landing, b.ang, b.kind, { flight = d.model, dur = 0.62, h = 1.5, lock = 0.65 })
			return
		end
		self:Fx(fin.label, o, "shot")
		self:PlaySeq(fin.seq, o, d, anchor, function(s)
			local fD = s.final.D
			local matAnchor = anchor * CFrame.new(fD[1], 0, -fD[2]) * CFrame.Angles(0, math.rad(fD[3]), 0)
			self:Award(o, Config.Scoring.Takedown, "TD")
			self:StartMat(o, d, matAnchor, fin.land, 0.62, { blend = 0.12 })
			if fin.cradle then
				self.st.cradleUntil = now() + 0.9
				self:Fx("BALLED UP — CRADLE!", o, "chance")
			end
		end)
	end

	function Match:GoBehindTakedown(o, d)
		local anchor = self.st.anchor
		self:Fx("GO BEHIND", o, "shot")
		self:PlaySeq("GoBehind", d, o, anchor, function()
			self:Award(o, Config.Scoring.Takedown, "TD")
			self:StartMat(o, d, anchor, "Base", 0.6, { blend = 0.15 })
		end)
	end

	-- Оба встают лицом друг к другу (выход, разрыв захвата)
	function Match:Separate(stay, other, gap)
		local a = groundOf(stay)
		local b = groundOf(other)
		local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if dir.Magnitude < 0.1 then
			dir = self.st.anchor and self.st.anchor.RightVector or Vector3.new(1, 0, 0)
		end
		dir = dir.Unit
		local pb = a + dir * (gap or 3.9)
		local cfA = CFrame.lookAt(a, pb)
		local cfB = CFrame.lookAt(pb, a)
		local A = self.slots.A
		if stay == A then
			self:GoNeutral(cfA, cfB)
		else
			self:GoNeutral(cfB, cfA)
		end
	end

	function Match:Escape(bottom, top, how)
		self:FinishNearFall()
		self:Fx(how or "ESCAPE", bottom, "def")
		self:Award(bottom, Config.Scoring.Escape, "E")
		self:Separate(bottom, top, 3.9)
	end

	function Match:Reversal(bottom, top)
		local oldTop = groundOf(top)
		local fwd = self.st.anchor.LookVector
		local newAnchor = CFrame.lookAt(oldTop, oldTop + Vector3.new(fwd.X, 0, fwd.Z))
		self:Fx("REVERSAL", bottom, "shot")
		self:Award(bottom, Config.Scoring.Reversal, "R")
		self:StartMat(bottom, top, newAnchor, "Base", 0.55, { blend = 0.45, lock = 0.4 })
	end

	function Match:FinishNearFall(noPoints)
		local st = self.st
		if not st or not st.nfT0 then
			return
		end
		local secs = now() - st.nfT0
		st.nfT0 = nil
		self:Ref("CountEnd", st.o)
		if noPoints then
			return
		end
		local S = Config.Scoring
		local pts = math.min(S.NearFallMax, math.floor(secs))
		if pts >= S.NearFallMin and st.o then
			self:Award(st.o, pts, "NF")
		end
	end

	--------------------------------------------------------------------------------------
	-- Нажатия в позициях
	--------------------------------------------------------------------------------------
	function Match:BattleAction(w, e, t)
		local st = self.st
		local role = self:RoleOf(w)
		if not role then
			return
		end
		if t < (st.lockUntil or 0) or t < (w.cd or 0) then
			return self:Reject(w, nil, "busy")
		end
		local a = e.a
		if not self:Spend(w, costKey(a), a == "Whizzer" or a == "HipHeist" or a == "Cut" or a == "Release") then
			return self:Reject(w, nil, "gassed")
		end
		w.cd = t + 0.4
		local B = Config.Battle
		-- ползунок тайминга: попал ли бегунок в твою зону в момент нажатия
		local q = nil
		if not JUDGE_FREE[a] then
			q = self:SliderJudge(w, role, t)
		end
		local open = q ~= nil
		local bonus = (q == "perfect") and Config.Slider.PerfectBonus or 1
		if q == "perfect" then
			w.stamina = math.min(Config.Stamina.Max, w.stamina + Config.Slider.PerfectRefund)
			self:Fx("PERFECT", w, "timing")
		end
		local oOpen = (role == "o") and open
		local dOpen = (role == "d") and open
		local o, d = st.o, st.d
		local ok = true
		if role == "o" then
			st.lastO = t
		else
			st.lastD = t
		end

		local function mv(okFlag)
			self:Broadcast({ type = "Mv", w = w.model, a = a, ok = okFlag, t0 = t, q = q or (JUDGE_FREE[a] and "free" or "miss") })
		end

		if self.state == "Leg" then
			if a == "Chain" and role == "o" then
				if oOpen then
					st.m = st.m + B.Leg.Chain * bonus
					st.kind = e.k or st.kind
					self:Fx("→ " .. Moves.Shots[st.kind].label, w, "hand")
					self:Publish(true)
				else
					st.m = st.m - B.Leg.ChainMiss
					ok = false
				end
			elseif a == "Whizzer" and role == "d" then
				if dOpen then
					st.m = st.m - B.Leg.Whizzer * bonus
					self:Fx("WHIZZER", w, "def")
				else
					st.m = st.m + B.Leg.WhizzerMiss
					ok = false
				end
			end
		elseif self.state == "Front" then
			if a == "SpinBehind" and role == "o" then
				if st.m >= B.Front.SpinAuto or (st.m >= B.Front.SpinMin * (bonus > 1 and 0.85 or 1) and oOpen) then
					mv(true)
					return self:GoBehindTakedown(o, d)
				end
				st.m = st.m - 0.2
				ok = false
				self:Fx("SPIN STOPPED", d, "def")
			elseif a == "Release" and role == "o" then
				mv(true)
				self:Fx("LET GO", w, "info")
				return self:Separate(d, o, 4.2)
			elseif a == "ReShot" and role == "d" then
				if dOpen and st.m < (bonus > 1 and 0.78 or 0.7) then
					mv(true)
					self:Fx("RE-SHOT", w, "shot")
					return self:StartLeg(d, o, e.k or "DoubleLeg", 0.45, st.anchor)
				end
				st.m = st.m + 0.15
				ok = false
			elseif a == "ClearHead" and role == "d" then
				st.m = st.m - (dOpen and B.Front.ClearHeadOpen * bonus or B.Front.ClearHead)
			end
		elseif self.state == "Mat" then
			local sub = st.sub
			local dHoldsBase = (self:CurrentHold(d) == "Base")
			local topDriving = (self:CurrentHold(o) == "Ride") or (t - (st.lastBreakdown or -10) < 0.7)
			if role == "d" then
				if a == "StandUp" and sub == "Base" then
					st.cradleUntil = t + B.Mat.CradleWindow -- колено поднято: окно для колыбели
					mv(true)
					self:Fx("STAND UP", w, "move")
					local my = st
					self:After(t + 0.5, function()
						if self.st ~= my or my.sub ~= "Base" then
							return
						end
						if my.m < (dOpen and 0.9 or 0.8) then
							my.m = math.max(0, my.m - 0.1 * bonus)
							self:SetSub("Up", "StandUp")
						else
							my.m = math.min(1, my.m + 0.08)
							my.tiltUntil = now() + 0.8
							self:Fx("CHOPPED DOWN", o, "def")
							self:SetSub("Flat", "Chopped")
						end
					end)
					w.cd = t + 0.6
					return
				elseif a == "SitOut" and sub == "Base" then
					mv(true)
					self:Fx("SIT-OUT", w, "move")
					local my = st
					self:After(t + 0.4, function()
						if self.st ~= my or my.sub ~= "Base" then
							return
						end
						if my.m < (dOpen and 0.85 or 0.75) then
							self:SetSub("Sit", "SitOut")
						else
							my.m = math.min(1, my.m + 0.05)
							self:SetSub("Flat", "Chopped")
						end
					end)
					w.cd = t + 0.5
					return
				elseif a == "Switch" and (sub == "Base" or sub == "Sit") then
					local success = st.m < 0.55 or (dOpen and topDriving and st.m < 0.85)
					mv(success)
					if success then
						return self:Reversal(d, o)
					end
					st.m = math.min(1, st.m + 0.15)
					st.tiltUntil = t + 0.9
					self:Fx("RE-SWITCHED", o, "def")
					self:SetSub("Flat", "Chopped")
					return
				elseif a == "Granby" and (sub == "Base" or sub == "Up") then
					mv(true)
					self:Fx("GRANBY", w, "move")
					local my = st
					st.lockUntil = t + 0.55
					self:After(t + 0.55, function()
						if self.st ~= my then
							return
						end
						local edge = dOpen and 0.1 or 0
						if my.m < 0.4 + edge then
							self:Escape(d, o, "GRANBY ESCAPE")
						elseif my.m < 0.65 + edge then
							my.m = my.m - 0.05
							self:SetSub("Base", "GranbyCaught")
						else
							self:StartExposure(o, d, my.anchor, 0.32, "Tilt", { blend = 0.35 })
						end
					end)
					return
				elseif a == "HandControl" then
					st.m = st.m - (dOpen and B.Mat.HandControlOpen * bonus or B.Mat.HandControl)
				elseif a == "CutHands" and sub == "Up" then
					if st.m < (dOpen and 0.6 or 0.45) then
						mv(true)
						return self:Escape(d, o, "CUT HANDS — ESCAPE")
					end
					st.m = st.m - 0.18
					ok = false
				elseif a == "TurnIn" and sub == "Sit" then
					if st.m < (dOpen and 0.62 or 0.5) then
						mv(true)
						return self:Escape(d, o, "TURN IN — ESCAPE")
					end
					st.m = math.min(1, st.m + 0.1)
					ok = false
				else
					ok = false
				end
			else
				if a == "Breakdown" and (sub == "Base" or sub == "Sit") then
					st.lastBreakdown = t
					if sub == "Sit" then
						if st.m >= 0.35 or oOpen then
							mv(true)
							st.m = math.min(1, st.m + 0.1)
							return self:SetSub("Base", "ReChop")
						end
						ok = false
					elseif (st.m >= 0.4 and not dHoldsBase) or st.m >= 0.7 or oOpen then
						mv(true)
						st.m = math.min(1, st.m + 0.15)
						self:Fx("BROKEN DOWN", w, "move")
						return self:SetSub("Flat", "Breakdown")
					else
						st.m = st.m - 0.1
						ok = false
					end
				elseif a == "HalfNelson" and sub == "Flat" then
					if t < (st.turnLock or 0) then
						ok = false
					elseif (st.m >= 0.55 and not (self:CurrentHold(d) == "BuildUp")) or st.m >= 0.8 or (oOpen and st.m >= 0.48) then
						mv(true)
						self:Fx("HALF NELSON", w, "shot")
						return self:StartExposure(o, d, st.anchor, 0.45, "Half", { blend = 0.45 })
					else
						st.m = st.m - 0.12
						ok = false
					end
				elseif a == "Cradle" and sub ~= "Up" then
					if t < (st.cradleUntil or 0) then
						mv(true)
						self:Fx("CRADLE!", w, "shot")
						return self:StartExposure(o, d, st.anchor, 0.62, "Cradle", { blend = 0.4 })
					end
					st.m = st.m - 0.15
					ok = false
					self:Fx("NO CRADLE", w, "miss")
				elseif a == "Tilt" and (sub == "Base" or sub == "Flat") then
					if st.m >= 0.72 or t < (st.tiltUntil or 0) or (oOpen and st.m >= 0.5) then
						mv(true)
						self:Fx("TILT", w, "shot")
						return self:StartExposure(o, d, st.anchor, 0.34, "Tilt", { blend = 0.4 })
					end
					st.m = st.m - 0.1
					ok = false
				elseif a == "MatReturn" and sub == "Up" then
					if st.m >= (oOpen and 0.28 or 0.4) then
						mv(true)
						st.m = math.min(1, st.m + 0.2)
						self:Fx("MAT RETURN", w, "shot")
						st.cradleUntil = now() + 0.35
						return self:SetSub("Flat", "MatReturn", { flight = d.model, dur = 0.5, h = 1.1 })
					end
					mv(false)
					return self:Escape(d, o, "ESCAPE")
				elseif a == "Cut" then
					mv(true)
					self:Fx("CUT LOOSE", w, "info")
					return self:Escape(d, o, "ESCAPE (CUT)")
				else
					ok = false
				end
			end
		elseif self.state == "Exposure" then
			if a == "HipHeist" and role == "d" then
				if dOpen then
					st.m = st.m - B.Exposure.HipHeist * bonus
					self:Fx("HIP HEIST", w, "def")
				else
					st.m = st.m + 0.05
					ok = false
				end
			end
		end
		st.m = math.clamp(st.m, 0, 1)
		mv(ok)
		self:Publish(true)
	end

	--------------------------------------------------------------------------------------
	-- Кадр позиции
	--------------------------------------------------------------------------------------
	function Match:BattleUpdate(dt, t)
		local st = self.st
		local o, d = st.o, st.d
		if not o or not d then
			return
		end
		self:SliderUpdate(t)
		-- действия «по удержанию» (например, CUT: держать HAND 0.5 с)
		for _, w in ipairs({ o, d }) do
			for slot, pressT in pairs(w.held) do
				if not w.trigDone[slot] then
					local e = self:SlotEntry(w, slot)
					if e and e.trig and t - pressT >= e.trig then
						w.trigDone[slot] = true
						self:BattleAction(w, e, t)
						if self.st ~= st then
							return
						end
					end
				end
			end
		end
		if t < (st.lockUntil or 0) then
			return
		end
		local B = Config.Battle
		local oh, dh = self:CurrentHold(o), self:CurrentHold(d)
		local eo, ed = self:Eff(o), self:Eff(d)
		local dm = 0

		if self.state == "Leg" then
			local L = B.Leg
			dm = dm + ((oh == "Drive") and L.Drive * eo or -L.PassiveO)
			dm = dm - ((dh == "HipsBack") and L.HipsBack * ed or -L.PassiveD)
			-- инерция позиции: кто глубже зашёл/дальше отбросил ноги — тому и легче
			dm = dm + (st.m - 0.5) * B.Momentum
			st.m = math.clamp(st.m + dm * dt, 0, 1)
			if st.m >= 1 then
				local blast = (oh == "Drive") and o.stamina > 35 and not self.tut
				return self:Takedown(o, d, st.kind, blast)
			elseif st.m <= 0 then
				self:Fx("SPRAWLED OUT", d, "def")
				return self:StartFront(d, o, 0.55, st.anchor, "sprawl")
			elseif t - st.tStart > Config.Rules.Stalemate + 1 then
				return self:Stop("Stalemate", "STALEMATE", 1.2, function()
					self:StartNeutral()
				end)
			end
		elseif self.state == "Front" then
			local F = B.Front
			dm = dm + ((oh == "Pressure") and F.Pressure * eo or -0.05)
			dm = dm - ((dh == "HeadUp") and F.HeadUp * ed or -0.05)
			dm = dm + (st.m - 0.5) * B.Momentum
			st.m = math.clamp(st.m + dm * dt, 0, 1)
			if st.m >= 1 then
				return self:GoBehindTakedown(o, d)
			elseif st.m <= 0 then
				self:Fx("HEAD UP — BACK TO NEUTRAL", d, "def")
				return self:Separate(d, o, 3.9)
			elseif t - st.tStart > Config.Rules.Stalemate then
				return self:Stop("Stalemate", "STALEMATE", 1.2, function()
					self:StartNeutral()
				end)
			end
		elseif self.state == "Mat" then
			local M = B.Mat
			local sub = st.sub
			if sub == "Up" then
				if oh == "Lock" then
					dm = dm + M.Lock * eo
				end
				if dh == "Post" then
					dm = dm - M.Post * ed
				end
			else
				if oh == "Ride" then
					dm = dm + M.Ride * eo
				end
				if dh == "Base" then
					dm = dm - M.Base * ed
				end
				if sub == "Flat" and dh ~= "BuildUp" then
					dm = dm + M.FlatDrift
				end
			end
			st.m = math.clamp(st.m + dm * dt, 0, 1)
			-- распластан: держи BUILD UP, чтобы встать на колени и руки
			if sub == "Flat" then
				if dh == "BuildUp" then
					st.build = st.build + dt * ed
					if st.build >= M.BuildUpTime then
						st.build = 0
						st.m = math.max(0, st.m - 0.1)
						st.cradleUntil = t + M.CradleWindow -- «сжался в комок» — окно для колыбели
						st.lastD = t
						self:SetSub("Base", "BuildUp")
						return
					end
				else
					st.build = math.max(0, st.build - dt * 0.5)
				end
			end
			if sub == "Up" and st.m <= 0.06 then
				return self:Escape(d, o, "ESCAPE")
			end
			-- пассивность в партере
			if self.running then
				local R = Config.Rules
				if t - st.lastD > R.StallBottom then
					st.lastD = t
					self:StallCall(d)
				elseif t - st.lastO > R.StallTop then
					st.lastO = t
					self:StallCall(o)
				end
			end
		elseif self.state == "Exposure" then
			local E = B.Exposure
			local mult = ({ Cradle = 1.25, Half = 1.0, Blast = 1.05, Tilt = 0.8 })[st.kind] or 1
			dm = dm + ((oh == "Sink") and E.Sink * eo * mult or -E.Passive)
			-- у самого края туше нижний бьётся отчаяннее
			local despair = (st.m > 0.8) and 1.5 or 1
			dm = dm - ((dh == "Bridge") and E.Bridge * ed * despair or -E.Passive)
			dm = dm + (st.m - 0.5) * B.Momentum
			st.m = math.clamp(st.m + dm * dt, 0, 1)
			-- критерий ниар-фолла: спина под углом < 45° к ковру
			if st.m >= E.Criteria then
				if not st.nfT0 then
					st.nfT0 = t
					self:Ref("Count", o)
					self:Publish(true)
				end
			elseif st.nfT0 then
				self:FinishNearFall()
			end
			if st.m >= E.Pinned then
				st.pinT0 = st.pinT0 or t
				if t - st.pinT0 >= Config.Scoring.FallSeconds then
					self:Ref("Fall", o)
					self:Fx("FALL!", o, "win")
					return self:EndMatch(o, "FALL")
				end
			else
				st.pinT0 = nil
			end
			if t - st.tStart > Config.Rules.Stalemate + 2 then
				-- долго без исхода: судья останавливает, очки за ниар-фолл засчитываются
				local top = o
				return self:Stop("Stalemate", "STALEMATE", 1.4, function()
					self:StartRefPosition(top)
				end)
			end
			if st.m <= 0 then
				self:FinishNearFall()
				self:Fx("FOUGHT OFF HIS BACK", d, "def")
				self:StartMat(o, d, st.anchor, "Flat", 0.5, { blend = 0.4 })
				self.st.turnLock = now() + 1.8 -- сразу снова перевернуть нельзя
				return
			end
		end

		-- вывалились за ковёр — рестарт (в партере — с той же позиции)
		local anchorPos = st.anchor and st.anchor.Position or groundOf(d)
		if not self:InBounds(anchorPos, 0.5) then
			local top = st.o
			local wasMat = (self.state == "Mat" or self.state == "Exposure")
			return self:Stop("OOB", "OUT OF BOUNDS", Config.Scoring.ResetDelay, function()
				if wasMat then
					self:StartRefPosition(top)
				else
					self:StartNeutral()
				end
			end)
		end
	end
end

return Positions
