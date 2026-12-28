---@diagnostic disable: undefined-global
--- Checks how components may use each other. The rules are described in AGENTS.md, "Communication between components".
local T, Harness = ...

local Case = T.Suite("Boundaries")

local TOC = "DelveCompanion_Mainline.toc"
local TRACKER_FILE = "Source/Services/ProgressTracker/ProgressTracker.lua"

--- Entry points which may use modules.
local ENTRY_POINTS = {
    ["Source/Bootstrap.lua"] = true,
    ["Source/Utility/SlashCmd.lua"] = true
}

---@param path string
---@return string
local function Read(path)
    local handle = assert(io.open(Harness.root .. "/" .. path, "r"))
    local text = handle:read("*a")
    handle:close()
    return (text:gsub("\r", ""))
end

--- Collect Lua files loaded by an XML file, including the nested ones.
---@param path string
---@param files string[]
local function CollectFromXml(path, files)
    local dir = path:match("^(.*/)")
    for tag, file in Read(path):gsub("<!%-%-.-%-%->", ""):gmatch("<(%a+)%s+file=\"([^\"]+)\"") do
        local nested = dir .. file:gsub("\\", "/")
        if tag == "Script" then
            files[#files + 1] = nested
        elseif tag == "Include" then
            CollectFromXml(nested, files)
        end
    end
end

--- All loaded Lua files of the addon, without the libraries and translations. Comments are removed.
---@return { path: string, layer: string, module: string?, source: string }[]
local function LoadSources()
    local paths = {}
    for line in Read(TOC):gmatch("[^\n]+") do
        local path = line:match("^(Source\\%S+)") or line:match("^(Data\\%S+)")
        if path then
            path = path:gsub("\\", "/")
            if path:find("%.xml$") then
                CollectFromXml(path, paths)
            else
                paths[#paths + 1] = path
            end
        end
    end

    local sources = {}
    for _, path in ipairs(paths) do
        sources[#sources + 1] = {
            path = path,
            layer = path:match("^Source/(%a+)/") or path:match("^(%a+)/"),
            module = path:match("^Source/Modules/(%a+)/"),
            source = Read(path):gsub("%-%-[^\n]*", "")
        }
    end
    return sources
end

local sources = LoadSources()

--- Files which attach components to the master table, by the name of the component.
local owners = {}
for _, file in ipairs(sources) do
    for name in ("\n" .. file.source):gmatch("\nDelveCompanion%.(%a+) = ") do
        owners[name] = file
    end
end

--- Run a check for each use of a component in another file.
---@param Check fun(file: table, owner: table, message: string)
local function ForEachUse(Check)
    for _, file in ipairs(sources) do
        -- Names of events have the same prefix, but they are strings.
        for name in file.source:gmatch("[^\"]DelveCompanion%.(%a+)") do
            local owner = owners[name]
            if owner and owner ~= file then
                Check(file, owner, file.path .. " uses " .. name)
            end
        end
    end
end

Case("finds the files and the components", function()
    T.True(#sources > 40)
    for name, layer in pairs({
        DelvesData = "Services", ProgressTracker = "Services", AddonSettings = "Settings", Launcher = "Utility",
        LootInfo = "Utility", EJExtension = "Modules", GossipExtension = "Modules", InDelveWidget = "Modules",
        PlayerChoiceExtension = "Modules", TooltipExtension = "Modules", WeeklyStats = "Modules"
    }) do
        T.NotNil(owners[name], name)
        T.Equals(owners[name].layer, layer, name)
    end
end)

Case("modules are used only by themselves and by entry points", function()
    ForEachUse(function(file, owner, message)
        if owner.module and not ENTRY_POINTS[file.path] then
            T.Equals(file.module, owner.module, message)
        end
    end)
end)

Case("services don't use utilities and settings", function()
    ForEachUse(function(file, owner, message)
        if file.layer == "Services" then
            T.False(owner.layer == "Utility" or owner.layer == "Settings", message)
        end
    end)
end)

Case("fields of the ProgressTracker are private", function()
    for _, file in ipairs(sources) do
        if file.path ~= TRACKER_FILE then
            T.Nil(file.source:match("[^\n]*DelveCompanion%.ProgressTracker%.%a[^\n]*"), file.path)

            -- The same through a local variable.
            for alias in file.source:gmatch("(%a+) = DelveCompanion%.ProgressTracker%f[^%w]") do
                T.Nil(file.source:match("[^\n]*%f[%w]" .. alias .. "%.%a[^\n]*"), file.path)
            end
        end
    end
end)
