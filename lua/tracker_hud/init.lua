-- lua/tracker_hud/init.lua

local M = {}

local config_module = require("tracker_hud.config")
local state = require("tracker_hud.state")
local context = require("tracker_hud.context")
local hud = require("tracker_hud.hud")
local adapter_loader = require("tracker_hud.adapters.loader")
local adapter_readiness = require("tracker_hud.adapters.readiness")
local namespace = require("tracker_hud.namespace")
local highlights = require("tracker_hud.highlights")
local visual_language = require("tracker_hud.visual_language")
local hex_width = require("tracker_hud.hex_width")
local analysis_cache = require("tracker_hud.analysis_cache")
local analysis_profile = require("tracker_hud.analysis_profile")
local presentation_mode = require("tracker_hud.presentation_mode")

local hud_group = vim.api.nvim_create_augroup("CodeBlockHUD", { clear = true })


local config = vim.deepcopy(config_module.defaults)
local registered_user_commands = {}


local function is_valid_window(winid)
    return winid and vim.api.nvim_win_is_valid(winid)
end

local function is_trackable_buffer(bufnr)
    if hud.is_panel_buffer(bufnr) then
        return false
    end

    if vim.b[bufnr].tracker_hud_panel then
        return false
    end

    if vim.bo[bufnr].buftype ~= "" then
        return false
    end

    return true
end

local function restore_source_focus()
    if config.display ~= "panel" then
        return
    end

    if is_valid_window(state.source_winid) then
        pcall(vim.api.nvim_set_current_win, state.source_winid)
    end
end

local function close_panel_before_source_quit()
    if config.display ~= "panel" then
        return
    end

    local bufnr = vim.api.nvim_get_current_buf()

    -- If the user is quitting the HUD panel itself, let normal :q happen.
    if hud.is_panel_buffer(bufnr) or vim.b[bufnr].tracker_hud_panel then
        return
    end

    -- A different normal window is not the published source owner.
    if not is_trackable_buffer(bufnr)
        or state.source_winid ~= vim.api.nvim_get_current_win()
        or state.source_bufnr ~= bufnr
    then
        return
    end

    hud.close_panel()
end

local function close_panel_if_source_window_closed(closed_winid)
    if not state.source_winid then
        return
    end

    if tostring(state.source_winid) ~= tostring(closed_winid) then
        return
    end

    local owner_winid = state.source_winid
    local owner_bufnr = state.source_bufnr
    vim.schedule(function()
        -- BufWinEnter or a cursor refresh can publish a replacement owner
        -- before this deferred callback runs. Never close its panel.
        if state.source_winid ~= owner_winid
            or state.source_bufnr ~= owner_bufnr
        then
            return
        end

        hud.close_panel()
        hud.clear(config)
        state.reset_source()
    end)
end

local function update_hud(event_args)
    -- Recorder owns temporary source positions; do not collect a second
    -- context through an ordinary autocmd. Do not eagerly load the recorder.
    local recorder = package.loaded["tracker_hud.analysis_range"]
    if event_args and type(recorder) == "table"
        and recorder.suppress_refresh() then
        return
    end
    local profile_token = nil
    local profile_finished = false
    local profile_updated = false
    local refresh_bufnr, refresh_winid

    local ok, err = pcall(function()
        local bufnr = vim.api.nvim_get_current_buf()

        -- Do not let the HUD panel become the analyzed source buffer.
        if not is_trackable_buffer(bufnr) then
            -- A utility window may coexist with a healthy source. But if
            -- it replaces the source in its own window, retire that owner.
            if state.source_winid == vim.api.nvim_get_current_win()
                and state.source_bufnr ~= bufnr
            then
                state.reset_source()
                hud.clear(config)
            end
            return
        end

        local winid = vim.api.nvim_get_current_win()
        local cursor = vim.api.nvim_win_get_cursor(winid)
        refresh_bufnr, refresh_winid = bufnr, winid

        profile_token =
            analysis_profile.begin_refresh(
                event_args
                    and event_args.event,
                bufnr,
                cursor
            )

        local phase =
            analysis_profile.begin_phase(
                profile_token,
                "context"
            )

        local current_context =
            context.get_cursor_context(
                bufnr,
                config,
                {
                    profile_token =
                        profile_token,
                }
            )

        analysis_profile.end_phase(
            profile_token,
            "context",
            phase
        )

        phase =
            analysis_profile.begin_phase(
                profile_token,
                "state"
            )

        local updated =
            state.update_source(
                bufnr,
                winid,
                cursor,
                current_context
            )

        analysis_profile.end_phase(
            profile_token,
            "state",
            phase
        )

        profile_updated =
            updated == true

        if not updated then
            analysis_profile.finish_refresh(
                profile_token,
                {
                    updated = false,
                }
            )
            profile_finished = true
            return
        end

        phase =
            analysis_profile.begin_phase(
                profile_token,
                "render"
            )

        hud.render(
            current_context,
            config,
            state.source_winid
        )

        analysis_profile.end_phase(
            profile_token,
            "render",
            phase
        )

        phase =
            analysis_profile.begin_phase(
                profile_token,
                "hex"
            )

        if current_context.unavailable then
            hex_width.clear_buffer(bufnr)
        else
            hex_width.refresh_buffer(bufnr, config, winid)
        end

        analysis_profile.end_phase(
            profile_token,
            "hex",
            phase
        )

        -- During plugin-created panel updates, source focus wins.
        restore_source_focus()

        analysis_profile.finish_refresh(
            profile_token,
            {
                updated = true,
            }
        )
        profile_finished = true
    end)

    if profile_token
        and not profile_finished
    then
        analysis_profile.finish_refresh(
            profile_token,
            {
                updated =
                    profile_updated,
                failed =
                    not ok,
            }
        )
    end

    if not ok then
        -- Drop the failed publication, including any previous context. Keep
        -- the attempted source owner only if still valid, so window-close
        -- cleanup works even while its HUD has no analysis.
        state.reset_source()
        if is_valid_window(refresh_winid)
            and vim.api.nvim_win_get_buf(refresh_winid) == refresh_bufnr
        then
            state.update_source(
                refresh_bufnr, refresh_winid,
                vim.api.nvim_win_get_cursor(refresh_winid), nil
            )
        end
        hud.clear(config)
        vim.notify(
            "tracker_hud error: "
                .. tostring(err),
            vim.log.levels.WARN
        )
    end
end


local function command_name(suffix)
    return namespace.name(config, suffix)
end


local function clear_registered_user_commands()
    for _, name in ipairs(registered_user_commands) do
        pcall(vim.api.nvim_del_user_command, name)
    end

    registered_user_commands = {}
end


local function register_user_command(suffix, callback, opts)
    local name = command_name(suffix)

    vim.api.nvim_create_user_command(name, callback, opts)
    table.insert(registered_user_commands, name)

    return name
end


local function resize_panel_command(command_opts)
    local requested_size = command_opts.args

    if requested_size == nil or requested_size == "" then
        vim.notify(
            "Usage: :" .. command_name("Size") .. " <number|auto>",
            vim.log.levels.INFO
        )
        return
    end

    hud.resize_panel(requested_size, config, state.source_context)
end


local function resize_panel_by(delta)
    local current_size = hud.get_panel_size()

    if not current_size then
        vim.notify("tracker_hud: panel is not open", vim.log.levels.WARN)
        return
    end

    local next_size = current_size + delta

    if next_size < 1 then
        next_size = 1
    end

    hud.resize_panel(next_size, config, state.source_context)    
end



local function auto_resize_panel()
    hud.resize_panel("auto", config, state.source_context)    
end



local function setup_keymaps()
    local keymaps = config.keymaps or {}

    if keymaps.enabled == false then
        return
    end

    local step = tonumber(keymaps.step) or 2

    if keymaps.increase_size then
        vim.keymap.set("n", keymaps.increase_size, function()
            resize_panel_by(step)
        end, {
            desc = "increase Tracker HUD panel size",
            silent = true,
            noremap = true,
        })
    end

    if keymaps.decrease_size then
        vim.keymap.set("n", keymaps.decrease_size, function()
            resize_panel_by(-step)
        end, {
            desc = "Decrease Tracker HUD panel size",
            silent = true,
            noremap = true,
        })
    end
    
    if keymaps.auto_size then
        vim.keymap.set("n", keymaps.auto_size, function()
            auto_resize_panel()
    end, {
            desc = "Auto-size Tracker HUD panel",
            silent = true,
            noremap = true,
        })

    end

    if keymaps.cycle_inspect_mode then
        vim.keymap.set("n", keymaps.cycle_inspect_mode, function()
            hud.cycle_inspect_mode()
        end, {
            desc = "Cycle Tracker HUD inspect mode",
            silent = true,
            noremap = true,
        })
    end

    if keymaps.cycle_presentation_mode then
        vim.keymap.set("n", keymaps.cycle_presentation_mode, function()
            local selected = presentation_mode.set_mode(config, "cycle")
            if selected and state.source_context then
                hud.update_panel()
            end
        end, {
            desc = "Cycle Tracker HUD presentation without re-analysis",
            silent = true,
            noremap = true,
        })
    end

    if keymaps.inspect_source then
        vim.keymap.set("n", keymaps.inspect_source, function()
            hud.inspect_source_at_cursor()
        end, {
            desc = "inspect source cursor in Tracker HUD",
            silent = true,
            noremap = true,
        })
    end

    if keymaps.expand_all_members_in_scope then
        vim.keymap.set("n", keymaps.expand_all_members_in_scope, function()
            hud.expand_all_members_in_scope()
        end, {
            desc = "Expand all Tracker HUD scope members in current scope",
            silent = true,
            noremap = true,
        })
    end

    if keymaps.collapse_all_members_in_scope then
        vim.keymap.set("n", keymaps.collapse_all_members_in_scope, function()
            hud.collapse_all_members_in_scope()
        end, {
            desc = "Collapse all Tracker HUD scope members in current scope",
            silent = true,
            noremap = true,
        })
    end

end


local function set_panel_position_command(command_opts)
    local requested_position = command_opts.args

    local valid_positions = {
        left = true,
        right = true,
        top = true,
        bottom = true,
    }

    if not valid_positions[requested_position] then 
        vim.notify(
            "Usage: :" .. command_name("Pos") .. " <left|right|top|bottom>",
            vim.log.levels.WARN
        )
        return
    end

    config.panel_position = requested_position
    
    if config.display ~= "panel" then 
        vim.notify(
            "tracker_hud: panel_position set to '".. requested_position .."'",
            vim.log.levels.INFO
        )
        return
    end

    hud.reopen_panel()

    if state.source_context then
        hud.render(state.source_context, config, state.source_winid)
    end
end


local function visual_mode_usage()
    return "Usage: :" .. command_name("VisualMode") .. " <auto|rich|tagged|markers|plain>"
end


local function refresh_after_visual_language_change()
    highlights.setup(config)

    local current_bufnr = vim.api.nvim_get_current_buf()
    local current_winid = vim.api.nvim_get_current_win()

    if is_trackable_buffer(current_bufnr) then
        hex_width.refresh_buffer(current_bufnr, config, current_winid)
    end

    if state.source_context then
        hud.render(
            state.source_context,
            config,
            state.source_winid
        )
        return
    end

    hud.refresh()
end


local function set_visual_mode_command(command_opts)
    local requested_mode = command_opts.args

    if requested_mode == nil or requested_mode == "" then
        vim.notify(
            "tracker_hud: visual mode is '"
                .. visual_language.resolve_visual_mode(config)
                .. "'. "
                .. visual_mode_usage(),
            vim.log.levels.INFO
        )
        return
    end

    local mode, err = visual_language.set_visual_mode(
        config,
        requested_mode
    )

    if not mode then
        vim.notify(
            "tracker_hud: "
                .. tostring(err or "invalid visual mode")
                .. ". "
                .. visual_mode_usage(),
            vim.log.levels.WARN
        )
        return
    end

    refresh_after_visual_language_change()

    vim.notify(
        "tracker_hud: visual mode set to '" .. mode .. "'",
        vim.log.levels.INFO
    )
end


local function presentation_mode_usage()
    return "Usage: :" .. command_name("Presentation")
        .. " <standard|learning|diagram|cycle>"
end


local function set_presentation_mode_command(command_opts)
    local requested = command_opts.args

    if requested == nil or requested == "" then
        vim.notify(
            "tracker_hud: presentation is '"
                .. presentation_mode.resolve(config)
                .. "'. "
                .. presentation_mode_usage(),
            vim.log.levels.INFO
        )
        return
    end

    local selected, err = presentation_mode.set_mode(
        config,
        requested
    )
    if not selected then
        vim.notify(
            "tracker_hud: " .. tostring(err)
                .. ". " .. presentation_mode_usage(),
            vim.log.levels.WARN
        )
        return
    end

    -- Re-render an existing snapshot, not source / effect analysis.
    -- Do not alter Inspect Mode, source cursor or expanded sections.
    if state.source_context then
        hud.update_panel()
    end

    vim.notify(
        "tracker_hud: presentation set to '" .. selected .. "'",
        vim.log.levels.INFO
    )
end


local function profile_usage()
    return "Usage: :"
        .. command_name("Profile")
        .. " [show|on|off|reset]"
end


local function profile_command(
    command_opts
)
    local requested =
        tostring(
            command_opts.args
            or ""
        )
        :lower()
        :gsub("^%s+", "")
        :gsub("%s+$", "")

    if requested == ""
        or requested == "show"
    then
        vim.notify(
            table.concat(
                analysis_profile
                    .format_report(),
                "\n"
            ),
            vim.log.levels.INFO
        )
        return
    end

    if requested == "on" then
        analysis_profile
            .set_enabled(true)

        if config.analysis
            and config.analysis.profile
        then
            config.analysis
                .profile.enabled = true
        end

        vim.notify(
            "tracker_hud: profile capture on",
            vim.log.levels.INFO
        )
        return
    end

    if requested == "off" then
        analysis_profile
            .set_enabled(false)

        if config.analysis
            and config.analysis.profile
        then
            config.analysis
                .profile.enabled = false
        end

        vim.notify(
            "tracker_hud: profile capture off",
            vim.log.levels.INFO
        )
        return
    end

    if requested == "reset" then
        analysis_profile.reset()

        vim.notify(
            "tracker_hud: profile samples reset",
            vim.log.levels.INFO
        )
        return
    end

    vim.notify(
        profile_usage(),
        vim.log.levels.WARN
    )
end


-- A manual export uses the invoking source window and active setup config.
-- Never redirect from a panel to a cached source, and never overwrite.
local function capture_command(command_opts)
    if not is_trackable_buffer(vim.api.nvim_get_current_buf()) then
        vim.notify("tracker_hud: capture requires a source buffer",
            vim.log.levels.WARN)
        return
    end

    local ok, result, reason = pcall(function()
        return require("tracker_hud.analysis_export").capture_current(
            command_opts.args,
            config,
            {
                include_scope = true,
                include_low_level = true,
                include_rendered_text = command_opts.bang == true,
                inspect_mode = require("tracker_hud.inspect_mode").get_mode(),
            }
        )
    end)
    if not ok or not result then
        vim.notify("tracker_hud: capture failed: "
            .. tostring(ok and reason or result), vim.log.levels.WARN)
        return
    end

    vim.notify("tracker_hud: captured " .. tostring(result.bytes)
        .. " bytes of source analysis", vim.log.levels.INFO)
end


-- Use native Ex line ranges, not a second range parser. The first argument
-- is the exact traversal mode; the remaining text is one literal filename.
local function record_command(command_opts)
    if not is_trackable_buffer(vim.api.nvim_get_current_buf()) then
        vim.notify("tracker_hud: recording requires a source buffer", vim.log.levels.WARN)
        return
    end
    local motion, path = command_opts.args:match("^(%S+)%s+(.+)$")
    if command_opts.range == 0 or not path
        or (motion ~= "lines" and motion ~= "w" and motion ~= "W") then
        vim.notify("tracker_hud: usage: :{range}" .. command_name("Record")
            .. "[!] <lines|w|W> <filename>", vim.log.levels.WARN)
        return
    end
    local ok, result, reason = pcall(function()
        local recorder = require("tracker_hud.analysis_range")
        local opts = {
            cooperate = true,
            include_rendered_text = command_opts.bang == true,
            inspect_mode = require("tracker_hud.inspect_mode").get_mode(),
        }
        local first, last = command_opts.line1, command_opts.line2
        if motion == "lines" then
            return recorder.write_lines(first, last, path, config, opts)
        end
        opts.motion = motion
        return recorder.write_words(first, last, path, config, opts)
    end)
    if not ok or not result then
        vim.notify("tracker_hud: recording failed: "
            .. tostring(ok and reason or result), vim.log.levels.WARN)
        return
    end
    vim.notify("tracker_hud: recording " .. result.status .. ": "
        .. tostring(result.sample_count) .. " samples, "
        .. tostring(result.bytes) .. " bytes saved",
        result.status == "complete" and vim.log.levels.INFO or vim.log.levels.WARN)
end

local function record_cancel_command()
    -- Idle cancellation must not load the recorder or arm a future session.
    local recorder = package.loaded["tracker_hud.analysis_range"]
    if type(recorder) == "table" and recorder.cancel() then
        vim.notify("tracker_hud: recording cancellation requested", vim.log.levels.INFO)
    else
        vim.notify("tracker_hud: no active recording", vim.log.levels.INFO)
    end
end


local function adapter_status_command()
    local result =
        adapter_readiness.inspect(0)

    vim.notify(
        adapter_readiness.message(
            result
        ),
        result.ready
            and vim.log.levels.INFO
            or vim.log.levels.WARN
    )
end


local function cache_limit_usage()
    return analysis_cache.usage(command_name("CacheLimit"))
end


local function set_cache_limit_command(command_opts)
    local requested_value = command_opts.args

    if requested_value == nil or requested_value == "" then
        vim.notify(
            "tracker_hud: cache limit is "
                .. analysis_cache.describe(config)
                .. ". "
                .. cache_limit_usage(),
            vim.log.levels.INFO
        )
        return
    end

    local _limit, err = analysis_cache.set_limit(config, requested_value)

    if err then
        vim.notify(
            "tracker_hud: "
                .. tostring(err)
                .. ". "
                .. cache_limit_usage(),
            vim.log.levels.WARN
        )
        return
    end

    update_hud()

    vim.notify(
        "tracker_hud: cache limit set to "
            .. analysis_cache.describe(config),
        vim.log.levels.INFO
    )
end


function M.setup(opts)
    config = config_module.resolve(opts)

    analysis_profile.configure(
        config.analysis
            and config.analysis.profile
            or {}
    )

    -- Resolve once during setup so invalid public prefixes fail before any
    -- commands, keymaps, autocmds, or highlight groups are registered.
    namespace.prefix(config)
    highlights.setup(config)

    clear_registered_user_commands()

    local adapter_load_result =
        adapter_loader.reload(
            config.adapter_paths
        )

    for _, adapter_error in ipairs(
        adapter_load_result.errors
            or {}
    ) do
        vim.notify(
            "tracker_hud adapter load error: "
                .. tostring(adapter_error),
            vim.log.levels.WARN
        )
    end

    vim.api.nvim_clear_autocmds({
        group = hud_group,
    })

    vim.api.nvim_create_autocmd({
        "CursorMoved",
        "CursorMovedI",
        "BufWinEnter",
        "TextChanged",
        "TextChangedI",
    }, {
        group = hud_group,
        callback = update_hud,
    })

    -- Buffer unload can precede publication of a replacement source.
    -- Wait until the editor transition settles, then retire only the
    -- still-obsolete owner. Do not close or focus a replacement window.
    vim.api.nvim_create_autocmd("BufUnload", {
        group = hud_group,
        callback = function(args)
            if state.source_bufnr ~= args.buf then
                return
            end
            local owner_bufnr, owner_winid = args.buf, state.source_winid
            vim.schedule(function()
                if state.source_bufnr ~= owner_bufnr
                    or state.source_winid ~= owner_winid then
                    return
                end
                if vim.api.nvim_buf_is_valid(owner_bufnr)
                    and vim.api.nvim_buf_is_loaded(owner_bufnr)
                    and is_valid_window(owner_winid)
                    and vim.api.nvim_win_get_buf(owner_winid) == owner_bufnr then
                    return
                end
                state.reset_source()
                hud.clear(config)
            end)
        end,
    })

    vim.api.nvim_create_autocmd("BufWipeout", {
        group = hud_group,
        callback = function(args)
            require("tracker_hud.hud_nodes").forget_source(args.buf)
        end,
    })

    vim.api.nvim_create_autocmd("QuitPre", {
        group = hud_group,
        callback = close_panel_before_source_quit,
    })

    vim.api.nvim_create_autocmd("WinClosed", {
        group = hud_group,
        callback = function(args)
            close_panel_if_source_window_closed(args.match)
        end,
    })

    -- Colorschemes commonly clear user-defined highlight groups. Reapply our
    -- default semantic links whenever the active colorscheme changes.
    vim.api.nvim_create_autocmd("ColorScheme", {
        group = hud_group,
        callback = function()
            highlights.setup(config)

            local bufnr = vim.api.nvim_get_current_buf()

            if is_trackable_buffer(bufnr) then
                hex_width.refresh_buffer(
                    bufnr,
                    config,
                    vim.api.nvim_get_current_win()
                )
            end
        end,
    })

    register_user_command("Size", resize_panel_command, {
        nargs = 1,
        complete = function()
            return { "auto" }
        end,
        force = true,
    })

    register_user_command("Pos", set_panel_position_command, {
        nargs = 1,
        complete = function()
            return { "left", "right", "top", "bottom" }
        end,
        force = true,
    })

    register_user_command("VisualMode", set_visual_mode_command, {
        nargs = "?",
        complete = function()
            return visual_language.visual_mode_names()
        end,
        force = true,
    })

    register_user_command("Presentation", set_presentation_mode_command, {
        nargs = "?",
        complete = function()
            return presentation_mode.mode_names()
        end,
        force = true,
    })

    register_user_command("CacheLimit", set_cache_limit_command, {
        nargs = "?",
        complete = function()
            return { "on", "off", "200", "500", "1000" }
        end,
        force = true,
    })

    register_user_command("Profile", profile_command, {
        nargs = "?",
        complete = function()
            return { "show", "on", "off", "reset" }
        end,
        force = true,
    })

    register_user_command("Capture", capture_command, {
        nargs = 1,
        bang = true,
        force = true,
        desc = "Export current source analysis to a new JSON file (! includes section text)",
    })

    register_user_command("Record", record_command, {
        nargs = 1,
        range = true,
        bang = true,
        force = true,
        desc = "Record an explicit source line range (lines, w or W) to new JSON",
    })

    register_user_command("RecordCancel", record_cancel_command, {
        nargs = 0,
        force = true,
        desc = "Request cancellation of the active source recording",
    })

    register_user_command(
        "AdapterStatus",
        adapter_status_command,
        {
            nargs = 0,
            force = true,
        }
    )

    setup_keymaps()

    return adapter_load_result
end

return M
