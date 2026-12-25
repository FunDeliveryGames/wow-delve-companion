---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("Timing")

--- Load the component on its own, into a blank addon table: it must not need Delve Companion.
local function Start()
    local h = Harness.New()
    local addonTable = {}
    return h, h:LoadTiming("TestAddon", addonTable)
end

--- Create a timer that records the arguments of every run.
local function RecordingTimer(Timing, delaySec)
    local runs = {}
    local timer = Timing.NewTimer(delaySec, function(...)
        runs[#runs + 1] = { n = select("#", ...), ... }
    end)
    return timer, runs
end

--#region Independence

Case("doesn't reference any addon", function()
    for _, file in ipairs({ "Timing.lua", "Include.xml", "README.md" }) do
        local handle = assert(io.open(Harness.root .. "/" .. Harness.TIMING_DIR .. "/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()

        for _, name in ipairs({ "DelveCompanion", "BetterJourneys", "LegendaryArmory", "Lockit", "Logger" }) do
            T.Nil(source:find(name, 1, true), file .. " references " .. name)
        end
    end
end)

Case("exports itself to the addon table only", function()
    local h, Timing = Start()

    T.NotNil(Timing)
    T.Nil(rawget(h.env, "Timing"), "no global")
end)
--#endregion

--#region Timer

Case("a timer is idle until started and after it runs", function()
    local h, Timing = Start()
    local timer, runs = RecordingTimer(Timing, 1)
    h:Advance(5)
    T.False(timer:IsActive())
    T.Equals(#runs, 0)

    timer:Start()
    T.True(timer:IsActive())
    h:Advance(0.9)
    T.Equals(#runs, 0, "too early")
    h:Advance(0.1)
    T.Equals(#runs, 1)
    T.False(timer:IsActive())

    h:Advance(5)
    T.Equals(#runs, 1, "runs once per start")
end)

Case("a restart drops the pending run and keeps the last arguments", function()
    local h, Timing = Start()
    local timer, runs = RecordingTimer(Timing, 1)

    timer:Start("first")
    h:Advance(0.6)
    timer:Start("second")
    T.Equals(h:ActiveTimers(), 1)
    h:Advance(0.6)
    T.Equals(#runs, 0, "the delay starts over")

    h:Advance(0.4)
    T.Equals(#runs, 1)
    T.Equals(runs[1][1], "second")
end)

Case("a cancelled timer doesn't run and can be started again", function()
    local h, Timing = Start()
    local timer, runs = RecordingTimer(Timing, 1)
    timer:Cancel() -- Harmless when idle.

    timer:Start("cancelled")
    timer:Cancel()
    T.False(timer:IsActive())
    T.Equals(h:ActiveTimers(), 0)
    h:Advance(2)
    T.Equals(#runs, 0)

    timer:Start("again")
    h:Advance(1)
    T.Equals(runs[1][1], "again")
end)

Case("keeps nil arguments", function()
    local h, Timing = Start()
    local timer, runs = RecordingTimer(Timing, 1)

    timer:Start(nil, 2, nil)
    h:Advance(1)
    T.Equals(runs[1].n, 3)
    T.Nil(runs[1][1])
    T.Equals(runs[1][2], 2)

    timer:Start()
    h:Advance(1)
    T.Equals(runs[2].n, 0)
end)

Case("the callback can restart its own timer", function()
    local h, Timing = Start()
    local seen, timer = {}, nil
    timer = Timing.NewTimer(1, function(count)
        seen[#seen + 1] = timer:IsActive()
        if count > 1 then
            timer:Start(count - 1)
        end
    end)

    timer:Start(3)
    h:Advance(10)
    T.ListEquals(seen, { false, false, false }, "idle inside the callback")
    T.False(timer:IsActive())
end)

Case("an error in the callback doesn't leave the timer active", function()
    local h, Timing = Start()
    local timer = Timing.NewTimer(1, function()
        error("boom")
    end)

    timer:Start()
    T.False((pcall(h.Advance, h, 1)))
    T.False(timer:IsActive())
end)

Case("timers are independent", function()
    local h, Timing = Start()
    local first, firstRuns = RecordingTimer(Timing, 1)
    local second, secondRuns = RecordingTimer(Timing, 1)

    first:Start()
    second:Start()
    first:Cancel()
    h:Advance(1)
    T.Equals(#firstRuns, 0)
    T.Equals(#secondRuns, 1)
end)

Case("rejects invalid arguments", function()
    local _, Timing = Start()
    local function Noop() end

    T.Errors(function() Timing.NewTimer(nil, Noop) end, "delaySec")
    T.Errors(function() Timing.NewTimer(1) end, "callback")
    T.Errors(function() Timing.NewCountdown(0, Noop, Noop) end, "tickSec")
    T.Errors(function() Timing.NewCountdown(1, nil, Noop) end, "onTick")
    T.Errors(function() Timing.NewCountdown(1, Noop) end, "onFinish")
    T.Errors(function() Timing.NewCountdown(1, Noop, Noop):Start(0) end, "durationSec")
end)
--#endregion

--#region Countdown

--- Create a 1 s countdown that records its ticks and finishes.
local function RecordingCountdown(Timing)
    local ticks, finishes = {}, {}
    local countdown = Timing.NewCountdown(1, function(remainingSec)
        ticks[#ticks + 1] = remainingSec
    end, function(value)
        finishes[#finishes + 1] = value
    end)
    return countdown, ticks, finishes
end

Case("a countdown ticks right away, then every tick, then finishes once", function()
    local h, Timing = Start()
    local countdown, ticks, finishes = RecordingCountdown(Timing)

    countdown:Start(3, "tier")
    T.ListEquals(ticks, { 3 })
    h:Advance(2)
    T.ListEquals(ticks, { 3, 2, 1 })
    T.Equals(#finishes, 0)
    T.True(countdown:IsActive())

    h:Advance(1)
    T.ListEquals(ticks, { 3, 2, 1 }, "no tick at zero")
    T.ListEquals(finishes, { "tier" })
    T.False(countdown:IsActive())

    h:Advance(5)
    T.Equals(#finishes, 1)
end)

Case("both countdown callbacks get the extra arguments on every tick", function()
    local h, Timing = Start()
    local seen = {}
    local countdown = Timing.NewCountdown(1, function(_, a, b)
        seen[#seen + 1] = a .. b
    end, function(a, b)
        seen[#seen + 1] = "done" .. a .. b
    end)

    countdown:Start(2, "x", "y")
    h:Advance(2)
    T.ListEquals(seen, { "xy", "xy", "donexy" })
end)

Case("restarting a countdown leaves a single chain", function()
    local h, Timing = Start()
    local countdown, ticks, finishes = RecordingCountdown(Timing)

    countdown:Start(3, "old")
    h:Advance(1.5)
    countdown:Start(3, "new")
    T.Equals(h:ActiveTimers(), 1)
    h:Advance(2.9)
    T.ListEquals(ticks, { 3, 2, 3, 2, 1 })
    T.Equals(#finishes, 0, "the full duration applies again")
    h:Advance(0.1)
    T.ListEquals(finishes, { "new" })
end)

Case("a cancelled countdown calls nothing", function()
    local h, Timing = Start()
    local countdown, ticks, finishes = RecordingCountdown(Timing)

    countdown:Start(3)
    h:Advance(1)
    countdown:Cancel()
    T.False(countdown:IsActive())
    h:Advance(5)
    T.ListEquals(ticks, { 3, 2 })
    T.Equals(#finishes, 0)
end)

Case("a countdown can be cancelled from its tick", function()
    local h, Timing = Start()
    local countdown, finished = nil, false
    countdown = Timing.NewCountdown(1, function(remainingSec)
        if remainingSec == 2 then
            countdown:Cancel()
        end
    end, function()
        finished = true
    end)

    countdown:Start(3)
    h:Advance(5)
    T.False(finished)
    T.False(countdown:IsActive())
end)
--#endregion
