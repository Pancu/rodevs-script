-- client-side logic of the knife system, handles animations, remotes triggers, camera locking, mobile buttons
-- server-side logic is in PlayerEquipper
-- services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WeaponManagerClient = {}

do
	-- player and UI references
	local localPlayer = Players.LocalPlayer
	local knifeEquipBar = localPlayer:WaitForChild("PlayerGui")
		:WaitForChild("WeaponsGui")
		:WaitForChild("KnifeFrame")
		:WaitForChild("EquipBar")

	-- camera and remote event locals
	local cameraLockConn
	local events = ReplicatedStorage:WaitForChild("Events")
	local equipEvent = events:WaitForChild("EquipReplicate")
	local throwEvent = events:WaitForChild("RequestThrow")

	-- animation locals
	local animator
	local equipAnim = Instance.new("Animation")
	local equipIdleAnim = Instance.new("Animation")
	local throwAnim = Instance.new("Animation")
	local currentAnimTrack

	-- knife state
	local knifeEquipped = false
	local canPlayThrowAnim = true
	local EquipKnife
	local StyleButton

	local function start()
		-- get the character's animator
		local character = localPlayer.Character
		if character then
			animator = character:WaitForChild("Humanoid"):WaitForChild("Animator")
		end

		localPlayer.CharacterAdded:Connect(function(character)
			animator = character:WaitForChild("Humanoid"):WaitForChild("Animator")
		end)

		-- animation asset IDs
		equipAnim.AnimationId = "rbxassetid://82542729681639"
		equipIdleAnim.AnimationId = "rbxassetid://103681309967426"
		throwAnim.AnimationId = "rbxassetid://116322132544624"

		-- bind the initial equip action
		ContextActionService:BindAction("EquipKnife", EquipKnife, true, Enum.KeyCode.One)
		StyleButton(true)
	end

	WeaponManagerClient.start = start

	local LockCameraBehindPlayer
	local PlayEquipAnim
	local RequestThrowKnife
	local UnequipKnife

	-- handles equipping the knife
	function EquipKnife(_, state)
		if state ~= Enum.UserInputState.Begin then
			return
		end

		local succeeded = equipEvent:InvokeServer(true)
		if not succeeded then
			return
		end

		local barTweenEquip = TweenService:Create(knifeEquipBar, TweenInfo.new(0.5), {
			Size = UDim2.new(1, 0, 0.1, 0),
		})
		barTweenEquip:Play()

		print("Equipped")
		knifeEquipped = true

		LockCameraBehindPlayer()
		PlayEquipAnim()

		-- replace the equip action with the throw and unequip actions
		ContextActionService:BindAction(
			"ThrowKnife",
			RequestThrowKnife,
			false,
			Enum.UserInputType.MouseButton1,
			Enum.UserInputType.Touch
		)

		ContextActionService:UnbindAction("EquipKnife")
		ContextActionService:BindAction("UnequipKnife", UnequipKnife, true, Enum.KeyCode.One)

		StyleButton(false)
	end

	local ReleaseCamera

	-- handles unequipping the knife
	function UnequipKnife(_, state)
		if state ~= Enum.UserInputState.Begin then
			return
		end

		local succeeded = equipEvent:InvokeServer(false)
		if not succeeded then
			return
		end

		local barTweenUnequip = TweenService:Create(knifeEquipBar, TweenInfo.new(0.5), {
			Size = UDim2.new(0.1, 0, 0.1, 0),
		})
		barTweenUnequip:Play()

		print("Unequipped")
		knifeEquipped = false

		ReleaseCamera()

		ContextActionService:UnbindAction("ThrowKnife")
		ContextActionService:UnbindAction("UnequipKnife")
		ContextActionService:BindAction("EquipKnife", EquipKnife, true, Enum.KeyCode.One)

		StyleButton(true)
	end

	-- styles the ContextActionService button as an Equip/Unequip button
	function StyleButton(equip)
		local imageButton

		if equip then
			imageButton = ContextActionService:GetButton("EquipKnife")
		else
			imageButton = ContextActionService:GetButton("UnequipKnife")
		end

		if imageButton == nil then
			return
		end

		imageButton.Visible = false
		imageButton.Position = UDim2.new(0, 0, 0, 0)
		imageButton.Image = ""
		imageButton.Transparency = 0
		imageButton.PressedImage = ""
		imageButton.HoverImage = ""

		local buttonText = Instance.new("TextLabel")
		buttonText.Text = if equip then "<b>Equip</b>" else "<b>Unequip</b>"
		buttonText.Parent = imageButton
		buttonText.Position = UDim2.new(0.5, 0, 0.5, 0)
		buttonText.TextColor3 = Color3.new(1, 1, 1)
		buttonText.RichText = true
		buttonText.TextStrokeTransparency = 0
		buttonText.TextScaled = true
		buttonText.Size = UDim2.new(0.75, 0, 1, 0)
		buttonText.AnchorPoint = Vector2.new(0.5, 0.5)
		buttonText.TextWrapped = false
		buttonText.BackgroundTransparency = 1

		imageButton.Visible = true
	end

	-- locks the player's character rotation to the camera direction
	function LockCameraBehindPlayer()
		local camera = Workspace.CurrentCamera
		local playerCharacter = localPlayer.Character
		local playerRootPart = playerCharacter:WaitForChild("HumanoidRootPart")

		cameraLockConn = RunService.RenderStepped:Connect(function()
			local cameraPosition = camera.CFrame.Position
			local cameraLookDirection = camera.CFrame.LookVector * 50
			local lookDirection = cameraPosition + cameraLookDirection

			local lookPosition = Vector3.new(
				lookDirection.X,
				playerRootPart.Position.Y,
				lookDirection.Z
			)

			playerRootPart.CFrame = CFrame.new(playerRootPart.Position, lookPosition)

			camera.CFrame = camera.CFrame * CFrame.new(0, 3, 0)
		end)

		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end

	-- releases the camera and stops the equip animation
	function ReleaseCamera()
		Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		StopEquipAnim()

		if cameraLockConn then
			cameraLockConn:Disconnect()
			cameraLockConn = nil
		end

		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end

	-- plays the equip animation followed by the idle animation
	function PlayEquipAnim()
		canPlayThrowAnim = true

		if currentAnimTrack and currentAnimTrack.IsPlaying then
			currentAnimTrack:Stop()
		end

		currentAnimTrack = animator:LoadAnimation(equipAnim)
		currentAnimTrack.Looped = false
		currentAnimTrack:Play()

		task.delay(currentAnimTrack.Length - 0.1, function()
			if not knifeEquipped then
				return
			end

			currentAnimTrack = animator:LoadAnimation(equipIdleAnim)
			currentAnimTrack.Looped = true
			currentAnimTrack:Play()
		end)
	end

	-- stops the current equip/idle animation
	function StopEquipAnim()
		canPlayThrowAnim = false

		if currentAnimTrack then
			currentAnimTrack:Stop()
			currentAnimTrack.Looped = false
		end
	end

	-- requests a knife throw and plays the throw animation
	function RequestThrowKnife(_, state)
		if state ~= Enum.UserInputState.Begin then
			return
		end

		print("request")

		if not canPlayThrowAnim then
			return
		end

		canPlayThrowAnim = false
		currentAnimTrack:Stop()

		currentAnimTrack = animator:LoadAnimation(throwAnim)
		currentAnimTrack.Looped = false
		currentAnimTrack:Play()

		local animationConnection
		animationConnection = currentAnimTrack.Ended:Connect(function()
			if knifeEquipped then
				currentAnimTrack:Stop()

				currentAnimTrack = animator:LoadAnimation(equipIdleAnim)
				currentAnimTrack.Looped = true
				currentAnimTrack:Play()

				canPlayThrowAnim = true
			end

			animationConnection:Disconnect()
		end)

		print("Requesting throw event...")

		task.wait(0.1)
		throwEvent:FireServer(localPlayer:GetMouse().Hit.Position)
	end
end

return {
	WeaponManagerClient = WeaponManagerClient,
}
