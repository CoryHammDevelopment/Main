--[[
    Spreading Parasite System for Roblox Studio

    SETUP INSTRUCTIONS:
    1. Create a folder in ServerScriptService called "ParasiteSystem"
    2. Place this script inside that folder as a Script (not LocalScript)
    3. Create a Part in Workspace to serve as the initial parasite spawn point
    4. Name that part "ParasiteOrigin"

    The parasite will:
    - Slowly grow and spread across surfaces
    - Damage players and NPCs on contact
    - Create visual tendrils and pulsing effects
    - Spread to nearby surfaces over time
]]

-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- Configuration
local Config = {
    -- Growth Settings
    InitialSize = Vector3.new(2, 0.5, 2),
    MaxSize = Vector3.new(8, 1, 8),
    GrowthRate = 0.1, -- Size increase per second
    GrowthInterval = 0.5, -- How often to grow (seconds)

    -- Spreading Settings
    SpreadDistance = 12, -- How far it can spread
    SpreadChance = 0.3, -- 30% chance to spread each interval
    SpreadInterval = 3, -- Seconds between spread attempts
    MaxParasiteCount = 50, -- Maximum number of parasite nodes

    -- Combat Settings
    DamagePerSecond = 15,
    DamageInterval = 0.5,
    SlowdownMultiplier = 0.5, -- Players move 50% slower when infected
    InfectionDuration = 5, -- How long the slowdown lasts after leaving

    -- Visual Settings
    ParasiteColor = Color3.fromRGB(45, 20, 55), -- Dark purple
    TendrilColor = Color3.fromRGB(80, 30, 90), -- Lighter purple
    GlowColor = Color3.fromRGB(120, 40, 130), -- Bright purple glow
    PulseSpeed = 2, -- How fast the parasite pulses

    -- Audio (optional - set to nil if you don't have these)
    GrowthSoundId = nil, -- "rbxassetid://YOUR_SOUND_ID"
    DamageSoundId = nil, -- "rbxassetid://YOUR_SOUND_ID"
}

-- Parasite tracking
local parasiteNodes = {}
local infectedCharacters = {}
local parasiteFolder = nil

-- Create the parasite container folder
local function setupParasiteFolder()
    parasiteFolder = Instance.new("Folder")
    parasiteFolder.Name = "ParasiteSystem"
    parasiteFolder.Parent = workspace
    return parasiteFolder
end

-- Create visual effects for parasite node
local function createParasiteVisuals(node)
    -- Main glow effect
    local surfaceLight = Instance.new("SurfaceLight")
    surfaceLight.Color = Config.GlowColor
    surfaceLight.Brightness = 0.5
    surfaceLight.Range = 8
    surfaceLight.Face = Enum.NormalId.Top
    surfaceLight.Parent = node

    -- Particle effect for spores
    local sporeEmitter = Instance.new("ParticleEmitter")
    sporeEmitter.Name = "SporeEmitter"
    sporeEmitter.Color = ColorSequence.new(Config.GlowColor)
    sporeEmitter.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.1),
        NumberSequenceKeypoint.new(0.5, 0.3),
        NumberSequenceKeypoint.new(1, 0)
    })
    sporeEmitter.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.5),
        NumberSequenceKeypoint.new(1, 1)
    })
    sporeEmitter.Lifetime = NumberRange.new(1, 3)
    sporeEmitter.Rate = 5
    sporeEmitter.Speed = NumberRange.new(0.5, 2)
    sporeEmitter.SpreadAngle = Vector2.new(180, 180)
    sporeEmitter.Parent = node

    return surfaceLight, sporeEmitter
end

-- Create tendril decoration
local function createTendril(parentNode)
    local tendril = Instance.new("Part")
    tendril.Name = "Tendril"
    tendril.Size = Vector3.new(0.3, 0.1, math.random(1, 3))
    tendril.Color = Config.TendrilColor
    tendril.Material = Enum.Material.SmoothPlastic
    tendril.Anchored = true
    tendril.CanCollide = false
    tendril.CastShadow = false

    -- Random position on parent
    local parentSize = parentNode.Size
    local offsetX = (math.random() - 0.5) * parentSize.X * 0.8
    local offsetZ = (math.random() - 0.5) * parentSize.Z * 0.8
    local rotation = CFrame.Angles(
        math.rad(math.random(-30, 30)),
        math.rad(math.random(0, 360)),
        math.rad(math.random(-30, 30))
    )

    tendril.CFrame = parentNode.CFrame * CFrame.new(offsetX, parentSize.Y / 2, offsetZ) * rotation
    tendril.Parent = parasiteFolder

    -- Animate tendril growth
    local growTween = TweenService:Create(
        tendril,
        TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Size = tendril.Size * Vector3.new(1, 1, 1.5)}
    )
    growTween:Play()

    return tendril
end

-- Create a new parasite node
local function createParasiteNode(position, isOrigin)
    if #parasiteNodes >= Config.MaxParasiteCount and not isOrigin then
        return nil
    end

    local node = Instance.new("Part")
    node.Name = "ParasiteNode"
    node.Size = isOrigin and Config.InitialSize or Config.InitialSize * 0.5
    node.Position = position
    node.Color = Config.ParasiteColor
    node.Material = Enum.Material.SmoothPlastic
    node.Anchored = true
    node.CanCollide = true
    node.TopSurface = Enum.SurfaceType.Smooth
    node.BottomSurface = Enum.SurfaceType.Smooth

    -- Make it slightly transparent for organic look
    node.Transparency = 0.1

    -- Add to folder
    node.Parent = parasiteFolder

    -- Add visuals
    createParasiteVisuals(node)

    -- Create initial tendrils
    for i = 1, math.random(2, 4) do
        task.delay(i * 0.2, function()
            if node and node.Parent then
                createTendril(node)
            end
        end)
    end

    -- Track this node
    local nodeData = {
        part = node,
        createdAt = tick(),
        currentSize = node.Size,
        tendrils = {},
    }
    table.insert(parasiteNodes, nodeData)

    -- Play growth sound if available
    if Config.GrowthSoundId then
        local sound = Instance.new("Sound")
        sound.SoundId = Config.GrowthSoundId
        sound.Volume = 0.3
        sound.Parent = node
        sound:Play()
        Debris:AddItem(sound, 3)
    end

    return nodeData
end

-- Grow an existing parasite node
local function growNode(nodeData)
    local node = nodeData.part
    if not node or not node.Parent then return end

    local currentSize = node.Size
    local maxSize = Config.MaxSize

    -- Check if we can still grow
    if currentSize.X >= maxSize.X and currentSize.Z >= maxSize.Z then
        return false -- Fully grown
    end

    -- Calculate new size
    local growthAmount = Config.GrowthRate * Config.GrowthInterval
    local newSize = Vector3.new(
        math.min(currentSize.X + growthAmount, maxSize.X),
        math.min(currentSize.Y + growthAmount * 0.2, maxSize.Y),
        math.min(currentSize.Z + growthAmount, maxSize.Z)
    )

    -- Animate growth
    local growTween = TweenService:Create(
        node,
        TweenInfo.new(Config.GrowthInterval * 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Size = newSize}
    )
    growTween:Play()

    nodeData.currentSize = newSize

    -- Occasionally add new tendrils as we grow
    if math.random() < 0.3 then
        createTendril(node)
    end

    return true
end

-- Find a valid spread position
local function findSpreadPosition(sourceNode)
    local sourcePos = sourceNode.part.Position

    -- Cast rays in random directions to find surfaces
    local attempts = 5
    for i = 1, attempts do
        local angle = math.rad(math.random(0, 360))
        local distance = math.random(3, Config.SpreadDistance)

        local direction = Vector3.new(
            math.cos(angle) * distance,
            -5, -- Cast downward to find floor
            math.sin(angle) * distance
        )

        local rayOrigin = sourcePos + Vector3.new(direction.X, 5, direction.Z)
        local rayDirection = Vector3.new(0, -15, 0)

        local raycastParams = RaycastParams.new()
        raycastParams.FilterType = Enum.RaycastFilterType.Exclude
        raycastParams.FilterDescendantsInstances = {parasiteFolder}

        local result = workspace:Raycast(rayOrigin, rayDirection, raycastParams)

        if result then
            -- Check if too close to existing parasites
            local tooClose = false
            for _, nodeData in ipairs(parasiteNodes) do
                if nodeData.part and nodeData.part.Parent then
                    local dist = (nodeData.part.Position - result.Position).Magnitude
                    if dist < 4 then
                        tooClose = true
                        break
                    end
                end
            end

            if not tooClose then
                return result.Position + Vector3.new(0, 0.25, 0)
            end
        end
    end

    return nil
end

-- Spread parasite to new location
local function spreadParasite(sourceNode)
    if #parasiteNodes >= Config.MaxParasiteCount then
        return false
    end

    if math.random() > Config.SpreadChance then
        return false
    end

    local spreadPos = findSpreadPosition(sourceNode)
    if spreadPos then
        createParasiteNode(spreadPos, false)
        return true
    end

    return false
end

-- Apply damage and effects to a character
local function damageCharacter(character, humanoid)
    if not humanoid or humanoid.Health <= 0 then return end

    local damage = Config.DamagePerSecond * Config.DamageInterval
    humanoid:TakeDamage(damage)

    -- Visual feedback - red flash
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
            local originalColor = part.Color
            part.Color = Color3.fromRGB(255, 100, 100)
            task.delay(0.1, function()
                if part and part.Parent then
                    part.Color = originalColor
                end
            end)
        end
    end

    -- Play damage sound if available
    if Config.DamageSoundId then
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        if rootPart then
            local sound = Instance.new("Sound")
            sound.SoundId = Config.DamageSoundId
            sound.Volume = 0.5
            sound.Parent = rootPart
            sound:Play()
            Debris:AddItem(sound, 2)
        end
    end
end

-- Apply infection slowdown effect
local function applyInfection(character, humanoid)
    local characterId = character:GetFullName()

    if infectedCharacters[characterId] then
        -- Already infected, refresh duration
        infectedCharacters[characterId].expireTime = tick() + Config.InfectionDuration
        return
    end

    -- Store original walk speed
    local originalSpeed = humanoid.WalkSpeed

    -- Apply slowdown
    humanoid.WalkSpeed = originalSpeed * Config.SlowdownMultiplier

    -- Track infection
    infectedCharacters[characterId] = {
        character = character,
        humanoid = humanoid,
        originalSpeed = originalSpeed,
        expireTime = tick() + Config.InfectionDuration
    }

    -- Visual infection effect
    local infectionPart = Instance.new("Part")
    infectionPart.Name = "InfectionEffect"
    infectionPart.Size = Vector3.new(3, 4, 3)
    infectionPart.Transparency = 0.8
    infectionPart.Color = Config.GlowColor
    infectionPart.Material = Enum.Material.ForceField
    infectionPart.CanCollide = false
    infectionPart.Anchored = false

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = character:FindFirstChild("HumanoidRootPart")
    weld.Part1 = infectionPart
    weld.Parent = infectionPart

    infectionPart.CFrame = character.HumanoidRootPart.CFrame
    infectionPart.Parent = character
end

-- Check for characters touching parasite nodes
local function setupTouchDetection(nodeData)
    local node = nodeData.part

    node.Touched:Connect(function(hit)
        local character = hit.Parent
        local humanoid = character:FindFirstChildOfClass("Humanoid")

        if humanoid and humanoid.Health > 0 then
            -- Apply initial damage
            damageCharacter(character, humanoid)
            applyInfection(character, humanoid)
        end
    end)
end

-- Pulsing animation for all nodes
local function pulseNodes()
    for _, nodeData in ipairs(parasiteNodes) do
        local node = nodeData.part
        if node and node.Parent then
            local light = node:FindFirstChildOfClass("SurfaceLight")
            if light then
                local pulseValue = (math.sin(tick() * Config.PulseSpeed) + 1) / 2
                light.Brightness = 0.3 + pulseValue * 0.4
            end
        end
    end
end

-- Clean up expired infections
local function cleanupInfections()
    local currentTime = tick()

    for characterId, infectionData in pairs(infectedCharacters) do
        if currentTime >= infectionData.expireTime then
            -- Restore original speed
            if infectionData.humanoid and infectionData.humanoid.Parent then
                infectionData.humanoid.WalkSpeed = infectionData.originalSpeed
            end

            -- Remove infection effect
            if infectionData.character and infectionData.character.Parent then
                local effect = infectionData.character:FindFirstChild("InfectionEffect")
                if effect then
                    effect:Destroy()
                end
            end

            infectedCharacters[characterId] = nil
        end
    end
end

-- Clean up destroyed nodes
local function cleanupNodes()
    for i = #parasiteNodes, 1, -1 do
        local nodeData = parasiteNodes[i]
        if not nodeData.part or not nodeData.part.Parent then
            table.remove(parasiteNodes, i)
        end
    end
end

-- Main initialization
local function initialize()
    print("[Parasite System] Initializing...")

    -- Create folder
    setupParasiteFolder()

    -- Find origin point
    local origin = workspace:FindFirstChild("ParasiteOrigin")
    if not origin then
        warn("[Parasite System] No ParasiteOrigin part found! Creating one at origin...")
        origin = Instance.new("Part")
        origin.Name = "ParasiteOrigin"
        origin.Position = Vector3.new(0, 1, 0)
        origin.Size = Vector3.new(1, 1, 1)
        origin.Transparency = 1
        origin.CanCollide = false
        origin.Anchored = true
        origin.Parent = workspace
    end

    -- Create initial parasite node
    local initialNode = createParasiteNode(origin.Position, true)
    if initialNode then
        setupTouchDetection(initialNode)
    end

    -- Growth loop
    task.spawn(function()
        while true do
            task.wait(Config.GrowthInterval)
            for _, nodeData in ipairs(parasiteNodes) do
                growNode(nodeData)
            end
        end
    end)

    -- Spread loop
    task.spawn(function()
        while true do
            task.wait(Config.SpreadInterval)
            -- Only spread from larger nodes
            for _, nodeData in ipairs(parasiteNodes) do
                if nodeData.currentSize.X >= Config.InitialSize.X * 1.5 then
                    local newNode = spreadParasite(nodeData)
                    if newNode then
                        -- Find the newly created node and set up touch detection
                        local latestNode = parasiteNodes[#parasiteNodes]
                        if latestNode then
                            setupTouchDetection(latestNode)
                        end
                    end
                end
            end
            cleanupNodes()
        end
    end)

    -- Damage loop for characters standing on parasite
    task.spawn(function()
        while true do
            task.wait(Config.DamageInterval)

            for _, nodeData in ipairs(parasiteNodes) do
                local node = nodeData.part
                if node and node.Parent then
                    -- Check for overlapping characters
                    local region = Region3.new(
                        node.Position - node.Size / 2 - Vector3.new(1, 2, 1),
                        node.Position + node.Size / 2 + Vector3.new(1, 4, 1)
                    )

                    local partsInRegion = workspace:FindPartsInRegion3WithIgnoreList(region, {parasiteFolder}, 20)
                    local damagedCharacters = {}

                    for _, part in ipairs(partsInRegion) do
                        local character = part.Parent
                        if character and not damagedCharacters[character] then
                            local humanoid = character:FindFirstChildOfClass("Humanoid")
                            if humanoid and humanoid.Health > 0 then
                                damagedCharacters[character] = true
                                damageCharacter(character, humanoid)
                                applyInfection(character, humanoid)
                            end
                        end
                    end
                end
            end

            cleanupInfections()
        end
    end)

    -- Pulse animation loop
    RunService.Heartbeat:Connect(pulseNodes)

    print("[Parasite System] Initialized successfully!")
    print("[Parasite System] Parasite will spread from ParasiteOrigin")
end

-- Start the system
initialize()

--[[
    OPTIONAL: Remote Events for Game Integration

    You can add these to allow other scripts to interact with the parasite:

    -- In a RemoteEvent script:
    local ParasiteRemotes = Instance.new("Folder")
    ParasiteRemotes.Name = "ParasiteRemotes"
    ParasiteRemotes.Parent = game.ReplicatedStorage

    -- Create spawn event
    local SpawnEvent = Instance.new("BindableEvent")
    SpawnEvent.Name = "SpawnParasite"
    SpawnEvent.Parent = ParasiteRemotes

    SpawnEvent.Event:Connect(function(position)
        createParasiteNode(position, false)
    end)

    -- Create clear event
    local ClearEvent = Instance.new("BindableEvent")
    ClearEvent.Name = "ClearAllParasites"
    ClearEvent.Parent = ParasiteRemotes

    ClearEvent.Event:Connect(function()
        for _, nodeData in ipairs(parasiteNodes) do
            if nodeData.part then
                nodeData.part:Destroy()
            end
        end
        parasiteNodes = {}

        -- Clear folder
        for _, child in ipairs(parasiteFolder:GetChildren()) do
            child:Destroy()
        end
    end)
]]
