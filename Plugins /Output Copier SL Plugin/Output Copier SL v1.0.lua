-- Output Copier SL v1.0 --
-- LocalScript | Parent: StarterGui
-- Double tap the Output area to open Copy Mode, then select and copy the text.
-- By Mr. Ant, ChatGBT and Claude | TT: "mr.ant414"  GH: "MrAnt414".

-- Configuration --
local CONFIG = {
    -- HintConfig
    Text = "Double Tap Output to Copy",
    Visible = true, -- true / false
    AnchorFrom = "left", -- "left" / "right"
    Position = UDim2.new(0, 5, 0, 0), -- distance from the anchored edge of OutputFrame
    Size = UDim2.new(0, 145, 0, 24), -- with "right", keep the width in pixels (scale 0)
    TextSize = 11,
    TextTransparency = 0.48,
    Color = Color3.fromRGB(95, 95, 95),
}

-- Core --
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local TAG = "[Output Copier SL v1.0]"

local STUDIO = {
    Gui = "StudioGui",
    Output = "OutputFrame",
    Scroll = "ScrollingFrame",
    Label = "ErrorTextLabel",
    CloseButton = "ExitButton",
    Heading = "HeadingTextLabel",
}

local OWNED = {
    Hint = "CopyOutputHeaderHint",
    TextBox = "CopyModeTextBox",
    LegacyPanel = "CopyOutputReplaceVisual",
}

local TAP = {
    Interval = 0.4,
    Distance = 50,
    MoveTolerance = 15,
    StaleAfter = 1,
}

local WAIT_TIMEOUT = 10
local FOCUS_TIMEOUT = 0.5

local activeGui = nil
local bindVersion = 0
local isReady = false
local activeConnections = {}
local controllerConnections = {}

local outputFrame = nil
local originalScroll = nil
local sourceLabel = nil
local originalCloseButton = nil
local originalCloseButtonZIndex = nil
local originalScrollVisible = true

local copyTextBox = nil
local headerHintLabel = nil

local isCopyMode = false
local copySession = 0
local suppressFocusReturn = false

local lastTapTime = 0
local lastTapPos = nil
local pendingInput = nil
local pendingStartPos = nil
local pendingStartTime = 0

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(activeConnections, connection)
    return connection
end

local function disconnectAll()
    for _, connection in ipairs(activeConnections) do
        if connection.Connected then
            connection:Disconnect()
        end
    end
    table.clear(activeConnections)
end

local function restoreCloseButtonZIndex()
    if originalCloseButton and originalCloseButton.Parent and originalCloseButtonZIndex then
        pcall(function()
            originalCloseButton.ZIndex = originalCloseButtonZIndex
        end)
    end
end

local function cleanup()
    bindVersion += 1
    isReady = false
    suppressFocusReturn = true

    disconnectAll()

    if copyTextBox and copyTextBox:IsFocused() then
        copyTextBox:ReleaseFocus()
    end

    restoreCloseButtonZIndex()

    if isCopyMode and originalScroll and originalScroll.Parent then
        originalScroll.Visible = originalScrollVisible
    end

    if copyTextBox then
        copyTextBox:Destroy()
    end

    if headerHintLabel then
        headerHintLabel:Destroy()
    end

    activeGui = nil
    outputFrame = nil
    originalScroll = nil
    sourceLabel = nil
    originalCloseButton = nil
    originalCloseButtonZIndex = nil
    copyTextBox = nil
    headerHintLabel = nil

    originalScrollVisible = true
    isCopyMode = false
    lastTapTime = 0
    lastTapPos = nil
    pendingInput = nil
    suppressFocusReturn = false
end

local function cleanRichText(text)
    text = tostring(text or "")
    text = text:gsub("<br%s*/?>", "\n")
    text = text:gsub("<.->", "")
    text = text:gsub([[&nbsp;]], [[ ]])
    text = text:gsub([[&lt;]], [[<]])
    text = text:gsub([[&gt;]], [[>]])
    text = text:gsub([[&quot;]], function()
        return string.char(34)
    end)
    text = text:gsub([[&apos;]], function()
        return string.char(39)
    end)
    text = text:gsub([[&amp;]], [[&]])

    return text
end

local function getOutputText()
    local raw = sourceLabel and sourceLabel.Text or ""
    local text = tostring(raw)
    if sourceLabel and sourceLabel.RichText then
        text = cleanRichText(text)
    end
    text = text:gsub("%s+$", "")

    if text == "" then
        return "No output available."
    end

    return text
end

local function refreshCopyText()
    if not isReady or not copyTextBox or not isCopyMode then
        return
    end

    if not copyTextBox:IsFocused() then
        copyTextBox.Text = getOutputText()
    end
end

local function showViewer()
    if not originalScroll or not copyTextBox then
        return
    end

    local wasCopyMode = isCopyMode
    isCopyMode = false
    lastTapTime = 0
    copyTextBox.Visible = false

    if wasCopyMode then
        originalScroll.Visible = originalScrollVisible
    end
end

local function showCopyMode()
    if not isReady or not originalScroll or not copyTextBox then
        return
    end

    if not isCopyMode then
        originalScrollVisible = originalScroll.Visible
    end

    isCopyMode = true
    lastTapTime = 0
    copySession += 1
    local mySession = copySession
    copyTextBox.Text = getOutputText()

    originalScroll.Visible = false
    copyTextBox.Visible = true

    task.defer(function()
        if not isReady or not isCopyMode or not copyTextBox then
            return
        end

        copyTextBox:CaptureFocus()

        task.defer(function()
            if isReady and isCopyMode and copyTextBox and copyTextBox:IsFocused() then
                pcall(function()
                    copyTextBox.SelectionStart = 1
                    copyTextBox.CursorPosition = #copyTextBox.Text + 1
                end)
            end
        end)
    end)

    task.delay(FOCUS_TIMEOUT, function()
        if isReady and isCopyMode and copySession == mySession
            and copyTextBox and not copyTextBox:IsFocused() then
            showViewer()
        end
    end)
end

local function handleOutputVisibilityChanged()
    if not outputFrame or outputFrame.Visible then
        return
    end

    suppressFocusReturn = true

    if copyTextBox and copyTextBox:IsFocused() then
        copyTextBox:ReleaseFocus()
    end

    showViewer()
    suppressFocusReturn = false
end

local function canDetectTaps()
    return isReady and outputFrame ~= nil and outputFrame.Visible and not isCopyMode
end

local function isInsideScroll(pos)
    local absPos = originalScroll.AbsolutePosition
    local absSize = originalScroll.AbsoluteSize

    return pos.X >= absPos.X and pos.X <= absPos.X + absSize.X
        and pos.Y >= absPos.Y and pos.Y <= absPos.Y + absSize.Y
end

local function handleTapBegan(input)
    local inputType = input.UserInputType
    if inputType ~= Enum.UserInputType.Touch
        and inputType ~= Enum.UserInputType.MouseButton1 then
        return
    end

    local now = os.clock()

    if pendingInput and now - pendingStartTime < TAP.StaleAfter then
        if pendingInput.UserInputType == inputType then
            pendingInput = nil
            lastTapTime = 0
        end
        return
    end
    pendingInput = nil

    if not canDetectTaps() then
        return
    end

    local pos = input.Position
    if not isInsideScroll(pos) then
        lastTapTime = 0
        return
    end

    pendingInput = input
    pendingStartPos = pos
    pendingStartTime = now
end

local function handleTapEnded(input)
    if input ~= pendingInput then
        return
    end

    local startPos = pendingStartPos
    pendingInput = nil

    if not canDetectTaps() then
        return
    end

    local endPos = input.Position
    if (endPos - startPos).Magnitude > TAP.MoveTolerance then
        lastTapTime = 0
        return
    end

    local now = os.clock()
    if lastTapPos and now - lastTapTime <= TAP.Interval
        and (endPos - lastTapPos).Magnitude <= TAP.Distance then
        lastTapTime = 0
        lastTapPos = nil
        showCopyMode()
    else
        lastTapTime = now
        lastTapPos = endPos
    end
end

local function isStudioGui(instance)
    return instance.Name == STUDIO.Gui and instance:IsA("ScreenGui")
end

local function waitForOutputUI(gui, version)
    local output = gui:WaitForChild(STUDIO.Output, WAIT_TIMEOUT)
    if not output or bindVersion ~= version then
        return nil
    end

    local scroll = output:WaitForChild(STUDIO.Scroll, WAIT_TIMEOUT)
    if not scroll or bindVersion ~= version then
        return nil
    end

    local label = scroll:WaitForChild(STUDIO.Label, WAIT_TIMEOUT)
    if not label or bindVersion ~= version then
        return nil
    end

    return output, scroll, label
end

local function removeStaleObjects()
    local foundStaleLayer = false

    for _, descendant in ipairs(outputFrame:GetDescendants()) do
        local name = descendant.Name
        if name == OWNED.Hint then
            descendant:Destroy()
        elseif name == OWNED.TextBox or name == OWNED.LegacyPanel then
            descendant:Destroy()
            foundStaleLayer = true
        end
    end

    if foundStaleLayer then
        originalScroll.Visible = true
    end
end

local function createHint()
    local x = CONFIG.Position.X
    local y = CONFIG.Position.Y

    local hint = Instance.new("TextLabel")
    hint.Name = OWNED.Hint
    hint.BackgroundTransparency = 1
    hint.BorderSizePixel = 0
    hint.Size = CONFIG.Size
    hint.Font = Enum.Font.SourceSans
    hint.Text = CONFIG.Text
    hint.TextSize = CONFIG.TextSize
    hint.TextColor3 = CONFIG.Color
    hint.TextTransparency = CONFIG.TextTransparency
    hint.TextYAlignment = Enum.TextYAlignment.Center
    hint.Visible = CONFIG.Visible ~= false
    hint.Active = false
    hint.Selectable = false

    if CONFIG.AnchorFrom == "right" then
        hint.Position = UDim2.new(1 - x.Scale, -(x.Offset + CONFIG.Size.X.Offset), y.Scale, y.Offset)
        hint.TextXAlignment = Enum.TextXAlignment.Right
    else
        hint.Position = CONFIG.Position
        hint.TextXAlignment = Enum.TextXAlignment.Left
    end

    local heading = outputFrame:FindFirstChild(STUDIO.Heading, true)
    hint.ZIndex = heading and heading:IsA("GuiObject")
        and (heading.ZIndex + 1) or (outputFrame.ZIndex + 1)
    hint.Parent = outputFrame

    headerHintLabel = hint
end

local function highestZIndex(root)
    local highest = root.ZIndex

    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("GuiObject") and descendant.ZIndex > highest then
            highest = descendant.ZIndex
        end
    end

    return highest
end

local function createCopyTextBox()
    local box = Instance.new("TextBox")
    box.Name = OWNED.TextBox
    box.AnchorPoint = originalScroll.AnchorPoint
    box.Position = originalScroll.Position
    box.Size = originalScroll.Size
    box.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    box.BackgroundTransparency = 0
    box.BorderColor3 = originalScroll.BorderColor3
    box.BorderSizePixel = originalScroll.BorderSizePixel
    box.ClearTextOnFocus = false
    box.MultiLine = true
    box.TextEditable = true
    box.TextWrapped = true
    box.TextXAlignment = sourceLabel.TextXAlignment
    box.TextYAlignment = sourceLabel.TextYAlignment
    box.TextColor3 = Color3.fromRGB(0, 0, 0)
    box.TextTransparency = 0
    box.TextStrokeTransparency = 1
    box.TextSize = sourceLabel.TextSize
    box.Font = sourceLabel.Font
    box.Text = getOutputText()
    box.Visible = false
    box.ZIndex = highestZIndex(originalScroll) + 2
    box.Parent = outputFrame

    local padding = Instance.new("UIPadding")
    local paddingSource = originalScroll:FindFirstChildOfClass("UIPadding")
    if paddingSource then
        padding.PaddingLeft = paddingSource.PaddingLeft
        padding.PaddingRight = paddingSource.PaddingRight
        padding.PaddingTop = paddingSource.PaddingTop
        padding.PaddingBottom = paddingSource.PaddingBottom
    else
        padding.PaddingLeft = UDim.new(0, 7)
        padding.PaddingRight = UDim.new(0, 7)
        padding.PaddingTop = UDim.new(0, 6)
        padding.PaddingBottom = UDim.new(0, 4)
    end
    padding.Parent = box

    copyTextBox = box
end

local function liftCloseButton()
    originalCloseButton = outputFrame:FindFirstChild(STUDIO.CloseButton, true)

    if originalCloseButton and originalCloseButton:IsA("GuiObject") then
        originalCloseButtonZIndex = originalCloseButton.ZIndex
        originalCloseButton.ZIndex = copyTextBox.ZIndex + 10
    else
        warn(TAG .. " ExitButton not found; the close button is left unchanged.")
    end
end

local function bindEvents(gui)
    connect(copyTextBox.FocusLost, function()
        if isCopyMode and not suppressFocusReturn then
            showViewer()
        end
    end)

    connect(sourceLabel:GetPropertyChangedSignal("Text"), refreshCopyText)
    connect(outputFrame:GetPropertyChangedSignal("Visible"), handleOutputVisibilityChanged)

    for _, property in ipairs({ "Position", "Size", "AnchorPoint" }) do
        connect(originalScroll:GetPropertyChangedSignal(property), function()
            if not copyTextBox then
                return
            end
            copyTextBox[property] = originalScroll[property]
        end)
    end

    connect(gui.AncestryChanged, function()
        if not gui:IsDescendantOf(playerGui) then
            cleanup()
        end
    end)

    connect(UserInputService.InputBegan, handleTapBegan)
    connect(UserInputService.InputEnded, handleTapEnded)
end

local function attachCopier(gui)
    if not gui or not isStudioGui(gui) then
        return
    end

    if activeGui == gui and isReady then
        return
    end

    cleanup()
    bindVersion += 1
    local myVersion = bindVersion
    activeGui = gui

    local foundOutput, foundScroll, foundLabel = waitForOutputUI(gui, myVersion)
    if not foundOutput then
        return
    end

    if not gui:IsDescendantOf(playerGui) then
        cleanup()
        return
    end

    if not foundScroll:IsA("ScrollingFrame") or not foundLabel:IsA("TextLabel") then
        warn(TAG .. " Output UI has unexpected object classes.")
        cleanup()
        return
    end

    outputFrame = foundOutput
    originalScroll = foundScroll
    sourceLabel = foundLabel

    removeStaleObjects()
    createHint()
    createCopyTextBox()
    liftCloseButton()
    bindEvents(gui)

    isReady = true
    refreshCopyText()
    print(TAG .. " attached")
end

table.insert(controllerConnections, playerGui.ChildAdded:Connect(function(child)
    if isStudioGui(child) then
        task.spawn(attachCopier, child)
    end
end))

table.insert(controllerConnections, playerGui.ChildRemoved:Connect(function(child)
    if child == activeGui then
        cleanup()
    end
end))

local existingGui = playerGui:FindFirstChild(STUDIO.Gui)
if existingGui and existingGui:IsA("ScreenGui") then
    task.spawn(attachCopier, existingGui)
end

local function stopController()
    cleanup()
    for _, connection in ipairs(controllerConnections) do
        if connection.Connected then
            connection:Disconnect()
        end
    end
    table.clear(controllerConnections)
end

script.Destroying:Connect(stopController)
script.AncestryChanged:Connect(function()
    if not script:IsDescendantOf(game) then
        stopController()
    end
end)

print(TAG .. " started")
