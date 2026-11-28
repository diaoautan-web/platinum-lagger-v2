-- PLATINUM LAGGER | Tiny Black GUI + Close/Reopen + Packet Burst + Anti-Lag + Anti-Ragdoll + Fly to Closest Player

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait(0.05)
	LocalPlayer = Players.LocalPlayer
end

local function resolveUiParent()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:FindFirstChild("PlayerGui")
	if pg then return pg end
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then return hui end
	end
	local okCore, core = pcall(function() return CoreGui end)
	if okCore and core then return core end
	return LocalPlayer
end

local UiParent = resolveUiParent()

pcall(function()
	for _, container in ipairs({ UiParent, LocalPlayer:FindFirstChildOfClass("PlayerGui"), CoreGui }) do
		if container then
			local old = container:FindFirstChild("PlatinumLaggerGui")
			if old then old:Destroy() end
		end
	end
end)

--// STATE
local State = {
	ServerPacketLagger = false,
	PlayerPacketLagger = false,
	AntiLag = true,
	AntiRagdoll = true,
	FlyingToClosest = false,
	FlySpeed = 62,
	Open = true,
}

local cachedRemotes = {}
local lastRemoteScan = 0
local lastAntiLagScan = 0
local cleanedInstances = {}

local function getChar()
	return LocalPlayer.Character
end

local function getRoot()
	local c = getChar()
	return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart")) or nil
end

local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid") or nil
end

--// REMOTE CACHE FOR PACKET BURSTS
local function refreshRemotes()
	if os.clock() - lastRemoteScan < 3 then return end
	lastRemoteScan = os.clock()
	local list = {}
	for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
		if desc:IsA("RemoteEvent") or desc:IsA("UnreliableRemoteEvent") then
			table.insert(list, desc)
			if #list >= 20 then break end
		end
	end
	cachedRemotes = list
end

-- Dedicated background loops with task.wait so your own client stays responsive
task.spawn(function()
	while true do
		if State.ServerPacketLagger then
			refreshRemotes()
			local root = getRoot()
			for _, rem in ipairs(cachedRemotes) do
				if rem and rem.Parent then
					pcall(function()
						if rem:IsA("UnreliableRemoteEvent") then
							rem:FireServer(root and root.CFrame or CFrame.identity, os.clock())
						elseif rem:IsA("RemoteEvent") then
							rem:FireServer("ping", os.clock())
						end
					end)
				end
			end
			task.wait(0.04)
		else
			task.wait(0.15)
		end
	end
end)

task.spawn(function()
	while true do
		if State.PlayerPacketLagger then
			refreshRemotes()
			local others = {}
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer and plr.Character then
					local pRoot = plr.Character:FindFirstChild("HumanoidRootPart")
					if pRoot then
						table.insert(others, pRoot.CFrame)
					end
				end
			end
			if #others > 0 then
				for _, rem in ipairs(cachedRemotes) do
					if rem and rem.Parent then
						pcall(function()
							if rem:IsA("UnreliableRemoteEvent") then
								rem:FireServer(others)
							elseif rem:IsA("RemoteEvent") then
								rem:FireServer("sync_players", others)
							end
						end)
					end
				end
			end
			task.wait(0.045)
		else
			task.wait(0.15)
		end
	end
end)

--// ANTI-LAG (REDUCES CLIENT RENDER LOAD)
local function runAntiLag()
	if not State.AntiLag then return end
	if os.clock() - lastAntiLagScan < 1.5 then return end
	lastAntiLagScan = os.clock()

	pcall(function()
		Lighting.GlobalShadows = false
		Lighting.FogEnd = 100000
	end)

	local char = getChar()
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if not cleanedInstances[obj] and (not char or not obj:IsDescendantOf(char)) then
			if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam") or obj:IsA("Fire") or obj:IsA("Smoke") or obj:IsA("Sparkles") then
				cleanedInstances[obj] = true
				pcall(function()
					obj.Enabled = false
				end)
			elseif obj:IsA("Decal") or obj:IsA("Texture") then
				cleanedInstances[obj] = true
				pcall(function()
					obj.Transparency = 1
				end)
			end
		end
	end
end

--// ANTI-RAGDOLL
local function runAntiRagdoll()
	if not State.AntiRagdoll then return end
	local char = getChar()
	local hum = getHum()
	local root = getRoot()
	if not char or not hum or hum.Health <= 0 then return end

	pcall(function()
		if hum.PlatformStand then hum.PlatformStand = false end
		if hum.Sit then hum.Sit = false end
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Ragdoll
			or st == Enum.HumanoidStateType.FallingDown
			or st == Enum.HumanoidStateType.Physics
		then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)

	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BallSocketConstraint") or desc:IsA("HingeConstraint") then
			pcall(function() desc.Enabled = false end)
		end
	end

	if root and root.AssemblyAngularVelocity.Magnitude > 14 then
		pcall(function() root.AssemblyAngularVelocity = Vector3.zero end)
	end
end

--// FLY TO CLOSEST PLAYER
local function getClosestPlayerRoot()
	local myRoot = getRoot()
	if not myRoot then return nil end

	local bestRoot = nil
	local bestDist = math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			local tRoot = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character:FindFirstChildWhichIsA("BasePart")
			if tRoot and (not hum or hum.Health > 0) then
				local d = (tRoot.Position - myRoot.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestRoot = tRoot
				end
			end
		end
	end
	return bestRoot, bestDist
end

local function stepFlyToClosest(dt, syncUiFn)
	if not State.FlyingToClosest then return end
	local hum = getHum()
	local root = getRoot()
	if not hum or not root or hum.Health <= 0 then
		State.FlyingToClosest = false
		if syncUiFn then syncUiFn() end
		return
	end

	local targetRoot, dist = getClosestPlayerRoot()
	if not targetRoot then
		State.FlyingToClosest = false
		if syncUiFn then syncUiFn() end
		return
	end

	local goalPos = targetRoot.Position + Vector3.new(0, 1.5, 0)
	local toGoal = goalPos - root.Position
	local remaining = toGoal.Magnitude

	if remaining <= 3.2 then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end)
		State.FlyingToClosest = false
		if syncUiFn then syncUiFn() end
		return
	end

	local stepDist = math.min(remaining, State.FlySpeed * dt)
	local nextPos = root.Position + toGoal.Unit * stepDist

	pcall(function()
		hum.PlatformStand = false
		root.AssemblyLinearVelocity = toGoal.Unit * State.FlySpeed
		root.CFrame = CFrame.lookAt(nextPos, targetRoot.Position)
	end)
end

--// TINY ALL-BLACK GUI ("Platinum lagger")
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "PlatinumLaggerGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = UiParent

local BlackUI = {
	Bg = Color3.fromRGB(0, 0, 0),
	Panel = Color3.fromRGB(10, 10, 10),
	RowOff = Color3.fromRGB(15, 15, 15),
	RowOn = Color3.fromRGB(34, 34, 34),
	Border = Color3.fromRGB(55, 55, 55),
	BorderActive = Color3.fromRGB(225, 225, 225),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(155, 155, 155),
}

local function styleBlack(obj, bg, borderCol, radius)
	obj.BackgroundColor3 = bg
	local stroke = Instance.new("UIStroke")
	stroke.Color = borderCol
	stroke.Thickness = 1
	stroke.Parent = obj
	if radius then
		Instance.new("UICorner", obj).CornerRadius = UDim.new(0, radius)
	end
	return stroke
end

local function makeDraggable(handle, target)
	local activeInp = nil
	local startPos = nil
	local startTarget = nil

	handle.InputBegan:Connect(function(inp)
		if not activeInp and (inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1) then
			activeInp = inp
			startPos = inp.Position
			startTarget = target.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(inp)
		if activeInp and inp == activeInp then
			if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseMovement then
				local delta = inp.Position - startPos
				target.Position = UDim2.new(
					startTarget.X.Scale,
					startTarget.X.Offset + delta.X,
					startTarget.Y.Scale,
					startTarget.Y.Offset + delta.Y
				)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(inp)
		if activeInp and inp == activeInp then
			activeInp = nil
		end
	end)
end

-- Tiny Main Window (178x188)
local MainWin = Instance.new("Frame")
MainWin.Name = "PlatinumLaggerWindow"
MainWin.Size = UDim2.new(0, 178, 0, 188)
MainWin.Position = UDim2.new(0, 12, 0.5, -94)
MainWin.Active = true
MainWin.Parent = ScreenGui
styleBlack(MainWin, BlackUI.Bg, BlackUI.Border, 8)

-- Reopen Button when Closed
local ReopenBtn = Instance.new("TextButton")
ReopenBtn.Name = "ReopenPlatinumLagger"
ReopenBtn.Size = UDim2.new(0, 114, 0, 24)
ReopenBtn.Position = UDim2.new(0, 12, 0.5, -12)
ReopenBtn.Visible = false
ReopenBtn.Font = Enum.Font.GothamBold
ReopenBtn.TextSize = 8
ReopenBtn.TextColor3 = BlackUI.Text
ReopenBtn.Text = "Platinum lagger"
ReopenBtn.Parent = ScreenGui
styleBlack(ReopenBtn, BlackUI.Bg, BlackUI.BorderActive, 6)
makeDraggable(ReopenBtn, ReopenBtn)

-- Header + Close ("X")
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 24)
Header.BorderSizePixel = 0
Header.Parent = MainWin
styleBlack(Header, BlackUI.Panel, BlackUI.Border, 8)
makeDraggable(Header, MainWin)

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(1, -28, 1, 0)
TitleLbl.Position = UDim2.new(0, 7, 0, 0)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextSize = 8
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.TextColor3 = BlackUI.Text
TitleLbl.Text = "Platinum lagger"
TitleLbl.Parent = Header

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 16, 0, 16)
CloseBtn.Position = UDim2.new(1, -20, 0.5, -8)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 8
CloseBtn.TextColor3 = BlackUI.Text
CloseBtn.Text = "X"
CloseBtn.Parent = Header
styleBlack(CloseBtn, BlackUI.Bg, BlackUI.BorderActive, 4)

-- Rows Container
local Scroll = Instance.new("ScrollingFrame")
Scroll.Size = UDim2.new(1, -10, 1, -30)
Scroll.Position = UDim2.new(0, 5, 0, 27)
Scroll.BackgroundTransparency = 1
Scroll.ScrollBarThickness = 2
Scroll.ScrollBarImageColor3 = BlackUI.BorderActive
Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
Scroll.Parent = MainWin

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 3)
layout.Parent = Scroll

layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	Scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 4)
end)

local rowSyncers = {}
local function syncAllRows()
	for _, fn in ipairs(rowSyncers) do
		fn()
	end
end

local function addToggle(order, label, getter, setter)
	local btn = Instance.new("TextButton")
	btn.LayoutOrder = order
	btn.Size = UDim2.new(1, 0, 0, 27)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 8
	btn.Parent = Scroll
	local st = styleBlack(btn, BlackUI.RowOff, BlackUI.Border, 6)

	local function refresh()
		local active = getter()
		btn.BackgroundColor3 = active and BlackUI.RowOn or BlackUI.RowOff
		btn.TextColor3 = active and BlackUI.Text or BlackUI.SubText
		st.Color = active and BlackUI.BorderActive or BlackUI.Border
		btn.Text = string.format("%s: %s", label, active and "ON" or "OFF")
	end

	table.insert(rowSyncers, refresh)
	refresh()

	btn.MouseButton1Click:Connect(function()
		setter(not getter())
		syncAllRows()
	end)
end

addToggle(1, "Server Packet Lagger", function() return State.ServerPacketLagger end, function(v) State.ServerPacketLagger = v end)
addToggle(2, "Players Packet Lagger", function() return State.PlayerPacketLagger end, function(v) State.PlayerPacketLagger = v end)
addToggle(3, "Anti Lag", function() return State.AntiLag end, function(v) State.AntiLag = v end)
addToggle(4, "Anti Ragdoll", function() return State.AntiRagdoll end, function(v) State.AntiRagdoll = v end)
addToggle(5, "Fly Closest Player", function() return State.FlyingToClosest end, function(v) State.FlyingToClosest = v end)

-- Close & Reopen
CloseBtn.MouseButton1Click:Connect(function()
	State.Open = false
	MainWin.Visible = false
	ReopenBtn.Visible = true
end)

ReopenBtn.MouseButton1Click:Connect(function()
	State.Open = true
	MainWin.Visible = true
	ReopenBtn.Visible = false
end)

-- Main Frame Loop
RunService.Heartbeat:Connect(function(dt)
	runAntiLag()
	runAntiRagdoll()
	stepFlyToClosest(dt, syncAllRows)
end)
