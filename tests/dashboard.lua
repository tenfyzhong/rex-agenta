package.path = "./lua/?/init.lua;./.test-deps/share/lua/5.1/?.lua;" .. package.path
local lu = require("luaunit")
local agenta = require("rex-agenta")

local ctx = {session_id = "session:work", block_id = "block:worker", client_id = "client:rex"}
local function dashboard(team, id)
    return {
        label = "Agenta Dashboard: " .. team, placement = "placed",
        block_id = "block:" .. id, window_id = "window:" .. id,
    }
end

TestDashboard = {}

function TestDashboard:setUp()
    self.bindings, self.blocks, self.commands = {}, {}, {}
    self.action, self.created, self.focused, self.selected, self.picker = nil, nil, nil, nil, nil
    self.answer, self.pickError, self.failure = nil, nil, nil
    self.process = {foreground = {cwd = "/my project"}}
    self.owner, self.title = ctx.client_id, "Agenta Dashboard"
    self.waited, self.onWait = 0, nil
    rex = {
        action = function(spec)
            lu.assertEquals(spec.name, "agenta_dashboard")
            self.action = spec.run
        end,
        bind = function(key, name) self.bindings[key] = name end,
        call = function(method, args)
            lu.assertEquals(args.session_id, ctx.session_id)
            if method == self.failure then return nil, "request failed" end
            if method == "session.list_blocks" then
                return {blocks = self.blocks}
            elseif method == "session.new_window" then
                self.created = args
                return {window_id = "window:new", block_ids = {"block:new"}}
            elseif method == "session.focus_block" then
                self.focused = args.block_id
                return {}
            end
            error("Unexpected method " .. method)
        end,
        block = {call = function(creator, method, args)
            lu.assertEquals(creator, "com.superlogical.terminal")
            if method == "size" or method == "title" then
                lu.assertEquals(args, {session_id = ctx.session_id, block_id = "block:new"})
                table.insert(self.commands, method)
                if method == "size" then return {owner = self.owner} end
                return {title = self.title}
            end
            lu.assertEquals(method, "process")
            lu.assertEquals(args, {session_id = ctx.session_id, block_id = ctx.block_id})
            return self.process
        end},
        exec = function(argv)
            lu.assertEquals(argv[1], "/bin/sleep")
            self.waited = self.waited + tonumber(argv[2])
            lu.assertTrue(self.waited <= 0.5)
            if self.onWait then self.onWait() end
            return {ok = true}
        end,
        client = {queue = function(method, args)
            table.insert(self.commands, method)
            lu.assertEquals(method, "session.select")
            lu.assertEquals(args.session_id, ctx.session_id)
            self.selected = args.window_id
        end},
        ui = {pick = function(options)
            self.picker = options.items
            if self.pickError then return nil, "failed", self.pickError end
            if not self.answer then return nil, "cancelled" end
            return options.items[self.answer]
        end},
    }
end

function TestDashboard:tearDown()
    rex = nil
end

function TestDashboard:testDefaultShortcut()
    agenta.setup()
    lu.assertIsFunction(self.action)
    lu.assertEquals(self.bindings, {["prefix/a"] = "agenta_dashboard", ["terminal_prefix/a"] = "agenta_dashboard"})
end

function TestDashboard:testCustomShortcutAndExecutable()
    agenta.setup({key = "g", executable = "/Applications/Local Tools/agenta"})
    lu.assertEquals(self.bindings, {["prefix/g"] = "agenta_dashboard", ["terminal_prefix/g"] = "agenta_dashboard"})
    self.action(ctx)
    lu.assertEquals(self.created.layout.block.options.command, {
        "/usr/bin/env", "-u", "AGENTA_TOKEN", "/Applications/Local Tools/agenta", "dashboard",
    })
end

function TestDashboard:testActionOnly()
    agenta.setup({key = false})
    lu.assertEquals(self.bindings, {})
    lu.assertIsFunction(self.action)
    self.action({})
    lu.assertNil(self.created)
end

function TestDashboard:testCreateTeamPicker()
    self.blocks = {
        {label = "Agenta Dashboard: old", placement = "detached", block_id = "block:old"},
        {label = "Worker", placement = "placed", block_id = "block:a", window_id = "window:a"},
    }
    agenta.setup()
    self.action(ctx)
    lu.assertEquals(self.created.window_label, "Agenta Dashboard")
    lu.assertTrue(self.created.focus)
    lu.assertEquals(self.commands, {"size", "title", "session.select"})
    lu.assertEquals(self.waited, 0)
    local block = self.created.layout.block
    lu.assertEquals(block.label, "Agenta Dashboard: Team picker")
    lu.assertEquals(block.flavor, "com.superlogical.terminal.shell")
    lu.assertEquals(block.options, {
        cwd = "/my project", shell = "none", exit = {on_completion = true},
        command = {"/usr/bin/env", "-u", "AGENTA_TOKEN", "agenta", "dashboard"},
    })
    lu.assertEquals(self.selected, "window:new")
end

function TestDashboard:testWaitsForInvokingClientAndDashboardStartup()
    self.owner, self.title = nil, ""
    local count = 0
    self.onWait = function()
        lu.assertNil(self.selected)
        count = count + 1
        if count == 1 then self.owner = "client:other" end
        if count == 2 then self.owner = ctx.client_id end
        if count == 3 then self.title = "Agenta Dashboard" end
    end
    agenta.setup()
    self.action(ctx)
    lu.assertEquals(count, 3)
    lu.assertEquals(self.selected, "window:new")
end

function TestDashboard:testMissingOwnerStillSelectsAfterBoundedWait()
    self.owner = nil
    agenta.setup()
    self.action(ctx)
    lu.assertTrue(self.waited > 0)
    lu.assertEquals(self.selected, "window:new")
end

function TestDashboard:testNoClientSkipsWait()
    agenta.setup()
    self.action({session_id = ctx.session_id})
    lu.assertEquals(self.commands, {"session.select"})
    lu.assertEquals(self.selected, "window:new")
end

function TestDashboard:testNoTerminalProcess()
    self.process = nil
    agenta.setup()
    self.action(ctx)
    lu.assertNil(self.created.layout.block.options.cwd)
    lu.assertEquals(self.selected, "window:new")
end

function TestDashboard:testReuseAutomaticDashboard()
    self.blocks = {dashboard("team1", "one")}
    agenta.setup()
    self.action(ctx)
    lu.assertNil(self.created)
    lu.assertNil(self.picker)
    lu.assertEquals(self.focused, "block:one")
    lu.assertEquals(self.commands, {"session.select"})
    lu.assertEquals(self.selected, "window:one")
end

function TestDashboard:testChooseBetweenSameTeamNames()
    self.blocks = {dashboard("dev", "1abcdef"), dashboard("dev", "2abcdef")}
    self.answer = 1
    agenta.setup()
    self.action(ctx)
    lu.assertNotEquals(self.picker[1], self.picker[2])
    lu.assertStrContains(self.picker[1], "dev")
    lu.assertEquals(self.focused, "block:1abcdef")
    lu.assertEquals(self.selected, "window:1abcdef")
    lu.assertNil(self.created)
end

function TestDashboard:testCancellationPreservesFocus()
    self.blocks = {dashboard("dev", "one"), dashboard("prod", "two")}
    agenta.setup()
    self.action(ctx)
    lu.assertEquals(#self.picker, 2)
    lu.assertNil(self.selected)
    lu.assertNil(self.focused)
    lu.assertNil(self.created)
end

function TestDashboard:testPickerFailureIsVisible()
    self.blocks = {dashboard("dev", "one"), dashboard("prod", "two")}
    self.pickError = "picker unavailable"
    agenta.setup()
    lu.assertErrorMsgContains("picker unavailable", self.action, ctx)
    lu.assertNil(self.created)
end

function TestDashboard:testFailedLookupDoesNotLaunchDuplicate()
    self.failure = "session.list_blocks"
    agenta.setup()
    lu.assertErrorMsgContains("request failed", self.action, ctx)
    lu.assertNil(self.created)
end

function TestDashboard:testFailedFocusDoesNotSelectAnotherTab()
    self.blocks = {dashboard("dev", "one")}
    self.failure = "session.focus_block"
    agenta.setup()
    lu.assertErrorMsgContains("request failed", self.action, ctx)
    lu.assertNil(self.selected)
    lu.assertNil(self.created)
end

os.exit(lu.LuaUnit.run())
