local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local TagService = require(script.Parent.Parent.Services.TagService)

local Camera = workspace.CurrentCamera
local Player = Players.LocalPlayer

--[[Grab]]
local Grab = {}
Grab.__index = Grab

--Private Properties
local PreparedAttribute = "Prepared"

--Private Methods
local function setUpConnections(self)

end

local function getProperties(instance: Instance, defaultProperties: {})
	local t = {}
	for property, _ in defaultProperties do
		pcall(function()
			t[property] = instance[property]
		end)
	end
	return t
end

local function applyProperties(instance: Instance, properties: {})
	for property, value in properties do
		pcall(function()
			instance[property] = value
		end)
	end
end

local function paint(object: Model, properties: {})
	local config = {}
	for index, instance in object:GetDescendants() do
		config[instance] = getProperties(instance, properties)
		applyProperties(instance, properties)
	end
	return config
end

local function unpaint(object: Model, config: {})
	if config == nil then warn("self.Config is nil") return end
	for index, instance in object:GetDescendants() do
		local properties = config[instance]
		if properties then
			applyProperties(instance, properties)
			config[instance] = nil
		end
	end
	table.clear(config)
end

local function mass(model: Model)
	local mass = 0
	for index, instance in model:GetDescendants() do
		if instance:IsA("BasePart") then
			mass += instance:GetMass()
		end
	end
	return mass
end

local function create(self)
	self.ToPart = Instance.new("Part")
	self.ToPart.Transparency = 1
	self.ToPart.CanCollide = false
	self.ToPart.CanQuery = false
	self.ToPart.CanTouch = false
	self.ToPart.Parent = self.Object
	self.ToPart.Anchored = true
	self.ToPart.Size = Vector3.new(1,1,1)

	self.Attachment0 = Instance.new("Attachment")
	self.Attachment0.Parent = self.Object.PrimaryPart

	self.Attachment1 = Instance.new("Attachment")
	self.Attachment1.Parent = self.ToPart

	self.AlignPosition = Instance.new("AlignPosition")
	self.AlignPosition.Attachment0 = self.Attachment0
	self.AlignPosition.Attachment1 = self.Attachment1
	self.AlignPosition.MaxForce = mass(self.Object) * workspace.Gravity * self.WeightMultiplier
	self.AlignPosition.Responsiveness = self.Responsiveness
	self.AlignPosition.Parent = self.Object.PrimaryPart

	self.AlignOrientation = Instance.new("AlignOrientation")
	self.AlignOrientation.Attachment0 = self.Attachment0
	self.AlignOrientation.Attachment1 = self.Attachment1
	self.AlignOrientation.Parent = self.Object.PrimaryPart
	self.AlignOrientation.RigidityEnabled = true

	self.Highlight = Instance.new("Highlight")
	self.Highlight.FillColor = Color3.fromRGB(0, 0, 0)
	self.Highlight.OutlineTransparency = 0.5
	self.Highlight.FillTransparency = 0.5
	self.Highlight.Parent = self.Object
end

local function destroy(self)
	self.Attachment0:Destroy()
	self.Attachment1:Destroy()
	self.AlignPosition:Destroy()
	self.AlignOrientation:Destroy()
	self.ToPart:Destroy()
	self.Highlight:Destroy()
end

local function isCloseEnough(self)
	local distance = (self.Object.PrimaryPart.Position - self.Character.Head.Position).Magnitude
	if distance > self.MaxGrabDistance then
		return false
	end
	return true
end

local function isValidGoal(part: BasePart, object: Model)
	return 
		part:HasTag("Goal") 
		and part:GetAttribute("Owner") == nil 
		and part:GetAttribute("Type") == object:GetAttribute("Type")
		and part:GetAttribute("Occupied") == false
end

local function getGoalCFrame(part: BasePart)
	local to = part:GetAttribute("To")
	if to then
		if typeof(to) == "CFrame" then
			return to
		elseif typeof(to) == "string" then
			-- Find object by ID using TagService
			local foundObject = nil
			for _, instance in game.Workspace:GetDescendants() do
				if instance:GetAttribute("ID") == to then
					foundObject = instance
					break
				end
			end
			if foundObject then
				if foundObject:IsA("Model") then
					return foundObject:GetPivot()
				else
					return foundObject.CFrame
				end
			end
		end
	else
		return part.CFrame
	end
end

local function goalPaint(self, toPaint: boolean)
	if toPaint and self.GoalConfig == nil then
		self.GoalConfig = paint(self.Object, {
			CanCollide = false,
			FillColor = Color3.fromRGB(255, 0, 0)
		})
	elseif not toPaint and self.GoalConfig ~= nil then
		unpaint(self.Object, self.GoalConfig)
		self.GoalConfig = nil
	end
end

local function setGoalData(self, part, cframe)
	if part == nil then
		self.GoalData = nil
	else
		self.GoalData = {
			Goal = part,
			CFrame = cframe
		}
	end	
end

local function pc(self)
	while RunService.RenderStepped:Wait() do
		if not isCloseEnough(self) then
			return self:Stop()
		end
		local location = UserInputService:GetMouseLocation()
		local ray = Camera:ViewportPointToRay(location.X, location.Y, 0)
		local result = workspace:Raycast(ray.Origin, ray.Direction*5000, self.Params)
		local torsoPosition = self.Character.Head.Position 
		local cframe
		local isGoal = false
		if result then
			if (result.Position - torsoPosition).Magnitude <= self.GrabRadius then
				if isValidGoal(result.Instance, self.Object) then
					cframe = getGoalCFrame(result.Instance)
					isGoal = true
				else
					cframe = CFrame.new(result.Position)
					cframe += result.Normal
				end
			else
				local direction = (result.Position - torsoPosition).Unit * self.GrabRadius
				cframe = CFrame.new(torsoPosition + direction)
				cframe += result.Normal
			end
		else
			cframe = CFrame.new(ray.Origin + ray.Direction*5000)
			local direction = (cframe.Position - torsoPosition).Unit * self.GrabRadius
			cframe = CFrame.new(torsoPosition + direction)
		end
		if isGoal then
			setGoalData(self, result.Instance, cframe)
			goalPaint(self, true)
		else
			setGoalData(self)
			goalPaint(self, false)
		end
		self.ToPart.CFrame = cframe
	end
end

local function mobile(self)
	while RunService.RenderStepped:Wait() do
		if not isCloseEnough(self) then
			return self:Stop()
		end
		local naturalCFrame
		if self.MovementMode == "Camera" then
			local lookVector = Camera.CFrame.LookVector
			naturalCFrame = CFrame.new(self.Character.Head.Position, self.Character.Head.Position + lookVector) 
		else
			local angle = Camera.CFrame:ToOrientation()
			local headPos = self.Character.Head.Position
			local torsoLookVector = self.Character.HumanoidRootPart.CFrame.LookVector
			naturalCFrame = CFrame.new(headPos, headPos + torsoLookVector)
			naturalCFrame = naturalCFrame*CFrame.Angles(angle, 0, 0)
		end
		naturalCFrame = naturalCFrame:ToWorldSpace(CFrame.new(0, 0, -self.GrabRadius))
		local origin = self.Character.Head.Position
		local result = workspace:Raycast(origin, (naturalCFrame.Position - origin), self.Params)
		local cframe
		if result then
			if isValidGoal(result.Instance, self.Object) then
				cframe = getGoalCFrame(result.Instance)
				setGoalData(self, result.Instance, cframe)
				goalPaint(self, true)
			else
				cframe = CFrame.new(result.Position)
				cframe += result.Normal
				setGoalData(self)
				goalPaint(self, false)				
			end
		else
			cframe = CFrame.new(naturalCFrame.Position)
			setGoalData(self)
			goalPaint(self, false)
		end
		self.ToPart.CFrame = cframe
	end
end

local function teleportTo(self, cframe)
	self.Object.PrimaryPart.Anchored = true
	self.Object:PivotTo(cframe)
end

local function runner(self)
	if self.Mode == "PCGrab" then
		pc(self)
	elseif self.Mode == "MobileGrab" then
		mobile(self)
	end
end

local function createDrop(self)
	if self.Mode ~= "MobileGrab" then return end
	ContextActionService:BindAction("MobileDrop", function(_, inputState, inputObject)
		if inputState ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
		self:Stop()
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.R)
	local button: ImageButton = ContextActionService:GetButton("MobileDrop")
	button.Size = UDim2.fromScale(0.4, 0.4)
	button.Position = UDim2.fromScale(0.2, 0.2)
	ContextActionService:SetTitle("MobileDrop", "Drop")
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = button
end

local function createMode(self)
	if self.Mode ~= "MobileGrab" then return end
	ContextActionService:BindAction("MobileMode", function(_, inputState, inputObject)
		if inputState ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
		local old = self.MovementMode
		if self.MovementMode == "Camera" then
			self.MovementMode = "Head"
		else
			self.MovementMode = "Camera"
		end
		ContextActionService:SetTitle("MobileMode", old)
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.R)
	ContextActionService:GetAllBoundActionInfo()
	local button: ImageButton = ContextActionService:GetButton("MobileMode")
	button.Size = UDim2.fromScale(0.35, 0.35)
	button.Position = UDim2.fromScale(0.6, 0)
	ContextActionService:SetTitle("MobileMode", "Head")
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = button
end

local function setCharacter(self)
	self.DeathEngine = coroutine.create(function()
		while true do
			local character = Player.Character or Player.CharacterAdded:Wait()
			self.Character = character
			character:WaitForChild("Humanoid").Died:Wait()
			self:Stop()
			Player.CharacterAdded:Wait()
		end
	end)
	coroutine.resume(self.DeathEngine)
end

--Public Methods
function Grab.new()
	local self = setmetatable({}, Grab)

	setCharacter(self)
	self.IsGrabbing = false

	self.Properties = {}

	self.MovementMode = "Camera"

	self.WeightMultiplier = 3
	self.Responsiveness = 50
	self.GrabRadius = 10
	self.MaxGrabDistance = 16

	return self
end

function Grab:Start(object: Model, mode: string)
	self.Object = object
	self.Mode = mode
	self.Params = RaycastParams.new()
	self.Params.FilterDescendantsInstances = {self.Object, self.Character}
	self.CFrame, self.Size = self.Object:GetBoundingBox()
	local success = script.Parent.Parent.Services.GrabService.Network:InvokeServer(self.Object, true)
	if not success then return end
	self.IsGrabbing = true
	self.Config = paint(self.Object, self.Properties)
	create(self)
	createDrop(self)
	createMode(self)
	self.Engine = coroutine.create(runner)
	coroutine.resume(self.Engine, self)
end

function Grab:Stop()
	if self.GoalData then
		teleportTo(self, self.GoalData.CFrame)
		paint(self.Object, {
			AssemblyLinearVelocity = Vector3.new(0,0,0),
			AssemblyAngularVelocity = Vector3.new(0,0,0)
		})
	end
	local success = script.Parent.Parent.Services.GrabService.Network:InvokeServer(self.Object, false, self.GoalData)
	if not success then return end
	self.IsGrabbing = false
	ContextActionService:UnbindAction("MobileDrop")
	ContextActionService:UnbindAction("MobileMode")
	unpaint(self.Object, self.Config)
	goalPaint(self, false)
	destroy(self)
	self.Grabbing = false
	pcall(function()
		coroutine.close(self.Engine)	
	end)
end

return Grab