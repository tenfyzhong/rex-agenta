local M = {}
local action = "agenta_dashboard"
local title = "Agenta Dashboard"
local prefix = title .. ": "

local function dashboards(session)
    local result, err = rex.call("session.list_blocks", {session_id = session})
    assert(result, err)
    local matches = {}
    for _, block in ipairs(result.blocks or {}) do
        if block.placement == "placed" and block.window_id and block.block_id
            and (block.label or ""):sub(1, #prefix) == prefix then
            matches[#matches + 1] = block
        end
    end
    return matches
end

local function choose(blocks)
    if #blocks == 1 then return blocks[1] end

    local labels, by_label = {}, {}
    for i, block in ipairs(blocks) do
        local label = i .. ". " .. block.label:sub(#prefix + 1)
        labels[i], by_label[label] = label, block
    end
    local selected, reason, detail = rex.ui.pick({
        title = "Choose an Agenta Dashboard", items = labels, confirm = "Open",
    })
    if not selected and reason ~= "cancelled" then
        error(detail or reason or "The dashboard picker is unavailable", 0)
    end
    return by_label[selected]
end

-- Rex can return a new window before the app knows its ID. Wait only on
-- creation, and still try selection on older clients or a slow startup.
local function wait_for_tab(ctx, block_id)
    if not ctx.client_id or not block_id then return end
    local target = {session_id = ctx.session_id, block_id = block_id}
    for _, delay in ipairs({"0.01", "0.02", "0.04", "0.08", "0.16"}) do
        local size = rex.block.call("com.superlogical.terminal", "size", target)
        if size and size.owner == ctx.client_id then
            local terminal = rex.block.call("com.superlogical.terminal", "title", target)
            if terminal and terminal.title == title then return end
        end
        -- The configuration VM lacks the script-only rex.sleep function.
        local pause = rex.exec({"/bin/sleep", delay})
        if not pause or not pause.ok then return end
    end
end

local function create(ctx, executable)
    local options = {
        shell = "none",
        -- Open as the local user, without inheriting a worker's credentials.
        command = {"/usr/bin/env", "-u", "AGENTA_TOKEN", "-u", "AGENTA_MCP_TOKEN", executable, "dashboard"},
        exit = {on_completion = true},
    }
    if ctx.block_id then
        local process = rex.block.call("com.superlogical.terminal", "process", {
            session_id = ctx.session_id, block_id = ctx.block_id,
        })
        options.cwd = process and process.foreground and process.foreground.cwd or nil
    end
    local result, err = rex.call("session.new_window", {
        session_id = ctx.session_id, window_label = title, focus = true,
        layout = {block = {
            flavor = "com.superlogical.terminal.shell",
            label = prefix .. "Team picker",
            options = options,
        }},
    })
    assert(result, err)
    wait_for_tab(ctx, result.block_ids and result.block_ids[1])
    return assert(result.window_id, "Rex did not return a dashboard window")
end

local function open(ctx, executable)
    if not ctx.session_id then return end
    local blocks = dashboards(ctx.session_id)
    local window
    if #blocks == 0 then
        window = create(ctx, executable)
    else
        local block = choose(blocks)
        if not block then return end
        local focused, err = rex.call("session.focus_block", {
            session_id = ctx.session_id, block_id = block.block_id,
        })
        assert(focused, err)
        window = block.window_id
    end
    -- The visible tab is selected by the client, independently of pane focus.
    rex.client.queue("session.select", {session_id = ctx.session_id, window_id = window})
end

function M.setup(options)
    options = options or {}
    local executable = options.executable or "agenta"
    local key = options.key
    if key == nil then key = "a" end
    rex.action({
        name = action, title = "Open Agenta Dashboard",
        run = function(ctx) open(ctx, executable) end,
    })
    if key then
        rex.bind("prefix/" .. key, action)
        rex.bind("terminal_prefix/" .. key, action)
    end
end

return M
