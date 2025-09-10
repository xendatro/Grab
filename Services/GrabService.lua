local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Signal = require(script.Parent.Parent.Classes.Signal)
local Grab = require(script.Parent.Parent.Classes.Grab)
local TagService = require(script.Parent.TagService)

--[[GrabService]]
local GrabService = {}

--Private Properties
local PCGrabActionName = "PCGrab"
local MobileGrabActionName = "MobileGrab"

local OwnedAttribute = "Owned"
local PreparedAttribute = "Prepared"

local Objects = {} -- Maps grab objects to their goals
local ChangedSignals = {} -- Maps goals to their change signals
local GrabObjects = {} -- Stores grab object data from TagService
local GoalObjects = {} -- Stores goal object data from TagService

--Client
local Camera = workspace.CurrentCamera
local Player = Players.LocalPlayer
local Character
if RunService:IsClient() then
	Character = Player.Character or Player.CharacterAdded:Wait()
	if not Character:IsDescendantOf(workspace) then
		Character.AncestryChanged:Wait()
	end
	GrabService.Grab = Grab.new(Character)
end

local GrabDistance = 14 --How far the player can grab from

--Public Properties
GrabService.EnteredGoal = Signal.new()
GrabService.LeftGoal = Signal.new()
GrabService.Grabbed = Signal.new()
GrabService.Dropped = Signal.new()

--Private Methods
local function getTarget(): BasePart?
	local mousePosition = UserInputService:GetMouseLocation()
	local ray = Camera:ViewportPointToRay(mousePosition.X, mousePosition.Y)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {Player.Character}
	params.FilterType = Enum.RaycastFilterType.Exclude
	local result: RaycastResult = workspace:Raycast(ray.Origin, ray.Direction*5000, params) or {}
	if not result.Position then return end
	if not Player.Character then return end
	if not Player.Character:IsDescendantOf(workspace) then return end
	if (result.Position - Player.Character.Head.Position).Magnitude > GrabDistance then return end
	return result.Instance
end

local function findFirstGrabAncestor(instance: Instance): Model?
	local current = instance
	while current do
		if current:HasTag("Grab") then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function verifyGrab(): Model | nil
	local target = getTarget()
	if target == nil then return end
	return findFirstGrabAncestor(target)
end

local function grab()
	local object = verifyGrab()
	if not object then return end
	return object
end

local function prepareGrab(object: Model)
	-- Destroy existing welds
	for index, instance in object:GetDescendants() do
		if instance:IsA("Weld") or instance:IsA("WeldConstraint") then
			instance:Destroy()
		end
	end

	-- Create primary part
	local primaryPart = Instance.new("Part")
	primaryPart.CFrame, primaryPart.Size = object:GetBoundingBox()
	primaryPart.Transparency = 1
	primaryPart.CanCollide = false
	primaryPart.Parent = object
	object.PrimaryPart = primaryPart

	-- Weld all parts to primary part
	for _, instance in object:GetDescendants() do
		if instance:IsA("BasePart") then
			instance.Anchored = false
			if instance ~= primaryPart then
				local constraint = Instance.new("WeldConstraint")
				constraint.Parent = instance
				constraint.Part0 = primaryPart
				constraint.Part1 = instance
			end
			if instance:IsA("MeshPart") then
				--instance.CollisionFidelity = Enum.CollisionFidelity.Box
			end
		end
	end

	object:SetAttribute(OwnedAttribute, "")
	object:SetAttribute(PreparedAttribute, true)

	return object -- Return the object for TagService storage
end

local function unprepareGrab(object: Model, data: any)
	-- Cleanup when grab object is removed
	if Objects[object] then
		local goal = Objects[object]
		if goal then
			goal:SetAttribute("Occupied", false)
		end
		Objects[object] = nil
	end
end

local function prepareGoal(goal: BasePart)
	goal.Transparency = 0.7
	goal.Anchored = true
	goal.CanCollide = false
	goal.CanTouch = false
	goal:SetAttribute("Occupied", false)
	goal:SetAttribute("Prepared", true)

	return goal -- Return the goal for TagService storage
end

local function unprepareGoal(goal: BasePart, data: any)
	-- Cleanup when goal is removed
	for object, currentGoal in Objects do
		if currentGoal == goal then
			Objects[object] = nil
			break
		end
	end

	if ChangedSignals[goal] then
		ChangedSignals[goal] = nil
	end
end

local function network(player: Player, object: Model, setOwnership: boolean, goalData: {})
	if object == nil then return false end
	if setOwnership then
		if object:GetAttribute(OwnedAttribute) ~= "" then return false end
		local goal = Objects[object]
		if goal then
			goal.CanQuery = true
			object.PrimaryPart.Anchored = false
			goal:SetAttribute("Occupied", false)
			Objects[object] = nil
			GrabService.LeftGoal:Fire(player, goal, object)
			if ChangedSignals[goal] then
				ChangedSignals[goal]:Fire(player)
			end
		end
		object.PrimaryPart:SetNetworkOwner(player)
		object:SetAttribute(OwnedAttribute, player.Name)
		GrabService.Grabbed:Fire(player, object)
	else
		if object:GetAttribute(OwnedAttribute) ~= player.Name then return false end
		if goalData then
			if goalData.Goal:GetAttribute("Occupied") then return false end
			goalData.Goal:SetAttribute("Occupied", true)
			goalData.Goal.CanQuery = false
			object.PrimaryPart.Anchored = true
			object:PivotTo(goalData.CFrame)
			Objects[object] = goalData.Goal
			GrabService.EnteredGoal:Fire(player, goalData.Goal, object)
			if ChangedSignals[goalData.Goal] then
				ChangedSignals[goalData.Goal]:Fire(player, object)
			end
		end
		if object.PrimaryPart.Anchored == false then
			object.PrimaryPart:SetNetworkOwner()			
		end
		object:SetAttribute(OwnedAttribute, "")
		GrabService.Dropped:Fire(player, object)
	end
	return true
end

local function handle(self, actionName, inputState, inputObject)
	if inputState ~= Enum.UserInputState.Begin then return end
	if self.Grab and self.Grab.IsGrabbing then
		self.Grab:Stop()
	else
		local object = grab()
		if object then
			self.Grab:Start(object, actionName)
		end
	end
end

local function getSignal(instance: Instance)
	local signal: RBXScriptSignal = ChangedSignals[instance]
	if not signal then
		signal = Signal.new()
		ChangedSignals[instance] = signal
	end
	return signal
end

--Public Methods
function GrabService:Start()
	assert(RunService:IsClient(), "Method cannot be used from the server.")
	ContextActionService:BindAction(PCGrabActionName, function(...)
		handle(self, ...)
		return Enum.ContextActionResult.Pass
	end, false, Enum.UserInputType.MouseButton1)
	ContextActionService:BindAction(MobileGrabActionName, function(...)
		if self.Grab and self.Grab.IsGrabbing then return Enum.ContextActionResult.Pass end
		handle(self, ...)
		return Enum.ContextActionResult.Pass
	end, false, Enum.UserInputType.Touch)
end

function GrabService:Stop()
	assert(RunService:IsClient(), "Method cannot be used from the server.")
	ContextActionService:UnbindAction(PCGrabActionName)
	ContextActionService:UnbindAction(MobileGrabActionName)
	if self.Grab and self.Grab.IsGrabbing then
		self.Grab:Stop()
	end
end

function GrabService:GetGrab(goal: BasePart): Model | nil
	for object, currentGoal in Objects do
		if currentGoal == goal then
			return object
		end
	end
end

function GrabService:GetGoal(grab: Model): BasePart | nil
	return Objects[grab]
end

function GrabService:GetGoalChangedSignal(goal: BasePart)
	return getSignal(goal)
end

--Connections
if RunService:IsServer() then
	script.Network.OnServerInvoke = network

	-- Set up TagService listeners
	TagService:Listen("Grab", prepareGrab, unprepareGrab)
	TagService:Listen("Goal", prepareGoal, unprepareGoal)
end

return GrabService