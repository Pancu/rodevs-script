-- server-side module script handling player knife equipping, throwing, and its effects (blood, ragdoll) called from a server script
-- client logic in WeaponManagerClient
-- services
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PlayerEquipper = {}

do
	-- player request cooldowns and ragdoll locals
	local playerEquipCooldown = {}
	local playerThrowKnifeCooldown = {}
	local ragdollDuration = 3
	local currentRagdolls = {}
	local ToggleRagdoll
	
	local function start()
		-- references
		local prefabKnife = ReplicatedStorage:WaitForChild("Prefabs"):WaitForChild("Knife")
		local playerToKnifeHolded = {}
		local events = ReplicatedStorage:WaitForChild("Events")
		local equipEvent = events:FindFirstChild("EquipReplicate")
		local throwEvent = events:WaitForChild("RequestThrow")
		local redParticle = ReplicatedStorage:WaitForChild("Prefabs"):WaitForChild("RedParticle")
		
		-- remote function to handle player equip
		equipEvent.OnServerInvoke = (function(player, hasEquipped)
			-- cooldown
			if playerEquipCooldown[player] ~= nil then
				print(player.Name .. " on equip cooldown")
				return false
			end
			
			playerEquipCooldown[player] = true
			task.spawn(function()
				task.wait(0.2)
				playerEquipCooldown[player] = nil
			end)
			
			-- unequip if the player has not requested to equip			
			if not hasEquipped then
				if playerToKnifeHolded[player] ~= nil then
					playerToKnifeHolded[player]:Destroy()
				end

				playerToKnifeHolded[player] = nil
				return true
			end
			
			-- equip
			local playerChar = player.Character
			local playerRightHandFrame = (playerChar:WaitForChild("RightHand")).CFrame
			local holdedKnife = (ReplicatedStorage:WaitForChild("Prefabs"):WaitForChild("Knife")):Clone()
			holdedKnife.Parent = playerChar
			playerToKnifeHolded[player] = holdedKnife
			
			local positionOffset = playerRightHandFrame *  CFrame.new(0, -.2, -1)
			local angleOffset = CFrame.Angles(math.rad(-90), 0, 0)
			holdedKnife.CFrame = positionOffset * angleOffset
			
			local constraint = holdedKnife:WaitForChild("WeldConstraint")
			constraint.Part1 = playerChar:WaitForChild("RightHand")
			return true
		end)
		
		-- remote function to handle player knife throw
		throwEvent.OnServerEvent:Connect(function(player, mousePos)
			-- cooldown
			if playerThrowKnifeCooldown[player] ~= nil then
				print(player.Name .. " on throw cooldown")
				return nil
			end
			
			playerThrowKnifeCooldown[player] = true
			task.spawn(function()
				task.wait(0.2)
				playerThrowKnifeCooldown[player] = nil
			end)
			
			-- setup throw
			local playerChar = player.Character
			local playerHandPos = (playerChar:WaitForChild("RightHand")).Position
			local newKnife = prefabKnife:Clone()
			
			newKnife.Parent = Workspace
			newKnife.Anchored = true
			
			local knifeFaceDir = CFrame.lookAt(playerHandPos, mousePos)
			local knifeRotOffset = CFrame.Angles(math.rad(-90), 0, 0) -- knife model has to get rotated -90 degrees X
			
			newKnife.CFrame = knifeFaceDir * knifeRotOffset
			
			local speed = 100
			local gravityMult = 20
			local gravityY = 0
			local raycastParams = RaycastParams.new()
			local excludeInstances = { playerChar }

			for _, knife in CollectionService:GetTagged("Knife") do
				table.insert(excludeInstances, knife)
			end

			raycastParams.ExcludeInstances = excludeInstances
			local knifeMoveConn
			
			-- throw
			knifeMoveConn = RunService.Heartbeat:Connect(function(deltaTime)
				gravityY += -gravityMult * deltaTime
				local position = newKnife.Position
				local upVector = newKnife.CFrame.UpVector
				local velocity = deltaTime * speed

				newKnife.Position = position + upVector * velocity

				local gravity = Vector3.new(0, gravityY * deltaTime, 0)
				newKnife.Position += gravity
				
				local lookOffset = newKnife.CFrame.LookVector * 0.2
				
				-- raycast a bit forward to see if we hit anything, else the knife could go through the hitbox
				local rayResult = Workspace:Spherecast(newKnife.Position, .1, upVector * velocity + lookOffset, raycastParams)
				
				if rayResult ~= nil then
					-- handle hit and disconnect the movement instantly
					print("HIT: " .. rayResult.Instance.Name)
					knifeMoveConn:Disconnect() -- now everything below here fires once per hit
					
					-- parent the knife to the hit instance, so it attaches itself to it
					newKnife.Parent = rayResult.Instance
					local newWeld = Instance.new("WeldConstraint")
					newWeld.Parent = newKnife
					newWeld.Part0 = newKnife
					newWeld.Part1 = rayResult.Instance
					newKnife.Anchored = false
					
					if rayResult.Instance.Parent == nil then
						return nil
					end
					
					-- handle damage and ragdoll
					local humanoid = rayResult.Instance.Parent:FindFirstChild("Humanoid")
					if humanoid == nil then
						return nil
					end
					
					if rayResult.Instance.Name == "Head" then
						humanoid:TakeDamage(50)
					else
						humanoid:TakeDamage(20)
					end
					humanoid.RequiresNeck = false
					if humanoid.Health > 0 then
						ToggleRagdoll(rayResult.Instance.Parent, true)
					end
					
					-- apply a force to the hit instance
					rayResult.Instance:ApplyImpulse(newKnife.CFrame.UpVector * 200)
					
					-- spawn blood particles
					for i = 0, 4 do
						local newParticle = redParticle:Clone()
						newParticle.Position = newKnife.Position
						newParticle.Parent = Workspace
						newParticle:ApplyImpulse(Vector3.new(math.random(-3, 3), math.random(-3, 3), math.random(-3, 3)))
						Debris:AddItem(newParticle, 3)
					end
					if humanoid.Health > 0 then
						task.delay(ragdollDuration, ToggleRagdoll, rayResult.Instance.Parent, false)
					end
				end
			end)
			task.delay(5, function() -- delete knife after a bit
				if knifeMoveConn then -- if for some reason it's still active, to avoid leaks
					knifeMoveConn:Disconnect()
				end

				if newKnife.Parent then
					newKnife:Destroy()
				end
			end)
		end)
	end
	
	PlayerEquipper.start = start
	
	-- handles character ragdolling, depending on the ragdoll boolean
	function ToggleRagdoll(character, ragdoll)
		local switch = currentRagdolls[character] ~= nil
		
		if switch then
			switch = ragdoll
		end
		if switch then
			return nil
		end
		
		local hum = character:FindFirstChild("Humanoid")
		
		-- ignore ragdoll if the player is dead (roblox already ragdolls it)
		if hum.Health <= 0 then
			return nil
		end
		
		-- switch humanoid states depending on the bool "ragdoll"
		hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, not ragdoll)
		hum.WalkSpeed = if ragdoll then 0 else 16
		hum.JumpHeight = if ragdoll then 0 else 7.2
		hum:SetStateEnabled(Enum.HumanoidStateType.Physics, not ragdoll)
		hum:ChangeState(if ragdoll then Enum.HumanoidStateType.Physics else Enum.HumanoidStateType.GettingUp)
		
		-- cooldown
		if ragdoll then
			currentRagdolls[character] = true
			task.delay(ragdollDuration, function()
				currentRagdolls[character] = nil
			end)
		end
		
		-- if ragdoll = true, disable all anim constraints and create costum joints
		-- if ragdoll = false, enable all anim constraints and delete costum joints
		for _, element in character:GetDescendants() do
			if element:IsA("AnimationConstraint") then
				element.Enabled = not ragdoll
				
				if ragdoll then
					local nativeAttach0 = element.Attachment0
					local nativeAttach1 = element.Attachment1
					local attach0 = Instance.new("Attachment", nativeAttach0.Parent)
					attach0.CFrame = nativeAttach0.CFrame
					attach0.Name = "RagdollAttach0"
					local attach1 = Instance.new("Attachment", nativeAttach1.Parent)
					attach1.CFrame = nativeAttach1.CFrame
					attach1.Name = "RagdollAttach1"
					local socket = Instance.new("BallSocketConstraint", element.Parent)
					socket.Attachment0 = attach0
					socket.Attachment1 = attach1
					socket.Name = "RagdollSocket"
					socket.LimitsEnabled = true
					socket.TwistLimitsEnabled = true
				else
					local socket = element.Parent:FindFirstChild("RagdollSocket")
					if socket then
						socket:Destroy()
					end
					
					local attach0 = element.Attachment0:FindFirstChild("RagdollAttach0")
					if attach0 then
						attach0:Destroy()
					end

					local attach1 = element.Attachment1:FindFirstChild("RagdollAttach1")
					if attach1 then
						attach1:Destroy()
					end
					
					local rootPart = character:FindFirstChild("HumanoidRootPart")
					rootPart:ApplyImpulse(Vector3.new(0, 2, 0))
				end
			end
		end
	end
end
return {
	PlayerEquipper = PlayerEquipper,
}
