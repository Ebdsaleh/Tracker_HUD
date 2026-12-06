-- lua/tracker_hud/hud.lua

local hud_sections = require("tracker_hud.hud_sections")
local hud_controls = require("tracker_hud.hud_controls")
local hud_nodes = require("tracker_hud.hud_nodes")
local inspect_mode = require("tracker_hud.inspect_mode")
local hud_inspect = require("tracker_hud.hud_inspect")
local highlights = require("tracker_hud.highlights")
local visual_language = require("tracker_hud.visual_language")
local hud_text = require("tracker_hud.hud_text")
local presentation_mode = require("tracker_hud.presentation_mode")
local learning_presenter = require("tracker_hud.presenters.learning")
local byte_diagram = require("tracker_hud.presenters.byte_diagram")
local register_state_bank = require("tracker_hud.presenters.register_state_bank")

local M = {}

local panel_bufnr = nil
local panel_winid = nil
local resolved_panel_size = nil
local last_context = nil
local last_config = nil
local last_source_winid = nil
local last_source_bufnr = nil
local last_source_tick = nil
local last_source_filetype = nil
local panel_line_targets = {}
-- Only actual returned panel targets carry this private provenance. Weak
-- keys avoid retaining rows from previous publications.
local target_owners = setmetatable({}, { __mode = "k" })



local function is_valid_window(winid)
    return winid and vim.api.nvim_win_is_valid(winid)
end

local function is_valid_buffer(bufnr)
    return bufnr and vim.api.nvim_buf_is_valid(bufnr)
end


local function source_window_matches(winid, bufnr)
    return is_valid_window(winid)
        and is_valid_buffer(bufnr)
        and vim.api.nvim_win_get_buf(winid) == bufnr
end

local function publication_is_current()
    return type(last_context) == "table" and not last_context.unavailable
        and source_window_matches(last_source_winid, last_source_bufnr)
        and vim.api.nvim_buf_is_loaded(last_source_bufnr)
        and vim.bo[last_source_bufnr].filetype == last_source_filetype
        and vim.api.nvim_buf_get_changedtick(last_source_bufnr) == last_source_tick
end

local function target_is_current(target)
    local owner = target_owners[target]
    return not owner or (owner.bufnr == last_source_bufnr
        and owner.tick == last_source_tick and owner.winid == last_source_winid
        and owner.filetype == last_source_filetype)
end

local function get_panel_cursor_location()
    if not is_valid_window(panel_winid) then
        return nil
    end

    local ok, cursor = pcall(vim.api.nvim_win_get_cursor, panel_winid)

    if not ok or not cursor then
        return nil
    end

    return {
        line = cursor[1],
        column = cursor[2],
    }
end


local function set_panel_cursor_location(cursor)
    if not cursor or not is_valid_window(panel_winid) or not is_valid_buffer(panel_bufnr) then
        return false
    end

    local line_count = vim.api.nvim_buf_line_count(panel_bufnr)
    local line = math.max(1, math.min(cursor.line or 1, line_count))
    local column = math.max(0, cursor.column or 0)

    pcall(vim.api.nvim_win_set_cursor, panel_winid, { line, column })

    return true
end


local function find_panel_line_for_target_id(target_id)
    if not target_id then
        return nil
    end

    for line_number, target in pairs(panel_line_targets or {}) do
        if target and target.id == target_id then
            return line_number
        end
    end

    return nil
end

local function statusline_escape(text)
    return tostring(text or ""):gsub("%%", "%%%%")
end


local function statusline_group(config, style)
    if not highlights.is_enabled(config or {}) then
        return ""
    end

    -- Plain mode retains its neutral text rather than leaking theme colors
    -- into the title/marker while the mode label is already colorless.
    if visual_language.resolve_visual_mode(config) == "plain" then
        style = "plain_text"
    end

    -- Each segment carries the charcoal surface as well as its own
    -- theme-provided foreground, so %#...# cannot flash the old grey bar.
    local group = highlights.statusline_segment_group(
        config or {},
        style
    )

    if not group then
        return ""
    end

    return "%#" .. group .. "#"
end


local function set_panel_statusline_surface(config)
    if not is_valid_window(panel_winid) then
        return
    end

    local group = highlights.statusline_background_group(config or {})
    if not group then
        return
    end

    -- Restrict the replacement to Tracker_HUD's panel. Preserve all other
    -- existing window-local highlight overrides if the split inherited any.
    local existing = vim.wo[panel_winid].winhighlight or ""
    local mappings = {}
    for mapping in existing:gmatch("[^,]+") do
        if not mapping:match("^%s*StatusLine:")
            and not mapping:match("^%s*StatusLineNC:")
        then
            table.insert(mappings, mapping)
        end
    end

    table.insert(mappings, "StatusLine:" .. group)
    table.insert(mappings, "StatusLineNC:" .. group)
    local updated = table.concat(mappings, ",")
    if updated ~= existing then
        vim.wo[panel_winid].winhighlight = updated
    end
end


local function set_panel_statusline(config)
    if not is_valid_window(panel_winid) then
        return
    end

    set_panel_statusline_surface(config)

    local title_group =
        statusline_group(
            config,
            "status_title"
        )

    local marker_group =
        statusline_group(
            config,
            "status_marker"
        )

    -- The statusline follows the focused core section's semantic color.
    -- Non-core adapter sections retain their existing Inspect Mode style.
    -- Plain mode deliberately remains white/colorless.
    local inspect_style = visual_language.section_title_style(
        inspect_mode.get_mode(),
        "inspect_mode"
    )

    if visual_language.resolve_visual_mode(config) == "plain" then
        inspect_style = "plain_text"
    end

    local inspect_group = statusline_group(
        config,
        inspect_style
    )

    vim.wo[panel_winid].statusline =
        title_group
        .. "Tracker HUD "
        .. marker_group
        .. "[-] "
        -- The prefix uses the normal statusline foreground. Only the current
        -- Inspect Mode name receives the section's theme-linked color.
        .. "%*"
        .. "Inspect: "
        .. inspect_group
        .. statusline_escape(inspect_mode.get_label())
        .. "%*"
end

local function get_panel_position(config)
    return config.panel_position or  "right"
end

local function is_vertical_panel(panel_position)
    return panel_position == "left" or panel_position == "right"
end

local function get_line_width(line)
    local ok, width = pcall(vim.fn.strdisplaywidth, line)

    if ok and width then
        return width
    end

    return #line
end

local function get_longest_line_width(lines)
    local longest = 0

    for _, line in ipairs(lines or {}) do
        local width = get_line_width(line)

        if width > longest then
            longest = width
        end
    end

    return longest
end

local function calculate_auto_panel_size(config, panel_position, lines)
    if is_vertical_panel(panel_position) then
        local width = get_longest_line_width(lines)
        local padding = config.panel_auto_width_padding or 2
        local fallback = config.panel_default_width or 52

        if width <= 0 then
            return fallback
        end

        return width + padding
    end

    local height = #(lines or {})
    local padding = config.panel_auto_height_padding or 2
    local fallback = config.panel_default_height or 9

    if height <= 0 then
        return fallback
    end

    return height + padding
end

local function get_resolved_panel_size(config, panel_position, lines)
    if resolved_panel_size then
        return resolved_panel_size
    end

    local requested_size = config.panel_size  or "auto"

    if requested_size == "auto" then
        resolved_panel_size = calculate_auto_panel_size(config, panel_position, lines)
        return resolved_panel_size
    end

    local numeric_size = tonumber(requested_size)

    if numeric_size then
        resolved_panel_size = numeric_size
        return resolved_panel_size
    end

    if is_vertical_panel(panel_position) then
        resolved_panel_size = config.panel_default_width or 52
    else
        resolved_panel_size = config.panel_default_height or 9
    end

    return resolved_panel_size
end

local function ensure_panel_buffer()
    if is_valid_buffer(panel_bufnr) then
        return panel_bufnr
    end

    panel_bufnr = vim.api.nvim_create_buf(false, true)

    vim.bo[panel_bufnr].buftype = "nofile"
    vim.bo[panel_bufnr].bufhidden = "hide"
    vim.bo[panel_bufnr].swapfile = false
    vim.bo[panel_bufnr].modifiable = false

    -- Internal marker only. Do NOT use filetype here.
    vim.b[panel_bufnr].tracker_hud_panel = true

    -- Toggle HUD sections from inside the panel.
    vim.keymap.set("n", "<CR>", function()
        require("tracker_hud.hud").toggle_section_at_panel_cursor()
    end, {
        buffer = panel_bufnr,
        silent = true,
        noremap = true,
        desc = "Toggle Tracker HUD section",
    })

    -- Jump from the selected HUD row to its source location.
    vim.keymap.set("n", "<Tab>", function()
        require("tracker_hud.hud").jump_to_target_source_at_panel_cursor()
    end, {
        buffer = panel_bufnr,
        silent = true,
        noremap = true,
        desc = "Jump to Tracker HUD row source",
    })


    -- Toggle HUD sections from inside the panel (mouse support).
    vim.keymap.set("n", "<2-LeftMouse>", function()
        require("tracker_hud.hud").toggle_section_at_panel_cursor()
    end, {
        buffer = panel_bufnr,
        silent = true,
        noremap = true,
        desc = "Toggle Tracker HUD section with double click",
    })


    pcall(vim.api.nvim_buf_set_name, panel_bufnr, "Tracker HUD")

    return panel_bufnr
end


local function target_has_diagnostic(targets, key)
    if type(targets) ~= "table" or type(targets.diagnostics) ~= "table" then
        return false
    end

    for _, diagnostic in ipairs(targets.diagnostics) do
        if type(diagnostic) == "table" and diagnostic.key == key then
            return true
        end
    end

    return false
end

local function append_target_part(
    line,
    targets,
    key,
    label
)
    local value = targets[key]

    if type(value) ~= "string"
        or value == ""
    then
        value = "<unknown>"
    end

    hud_text.append(
        line,
        label,
        "target_key"
    )

    hud_text.append(
        line,
        "=",
        "operator"
    )

    hud_text.append(
        line,
        value,
        "target_value"
    )

    if target_has_diagnostic(
        targets,
        key
    ) then
        hud_text.append(
            line,
            " ",
            nil
        )

        hud_text.append(
            line,
            "[?]",
            "diagnostic"
        )
    end
end


local function build_target_lines(targets)
    if type(targets) ~= "table" then
        return {}
    end

    local line = hud_text.new()

    hud_text.append(
        line,
        "Target:",
        "target_label"
    )

    hud_text.append(line, " ", nil)

    local parts = {
        {
            key = "architecture",
            label = "arch",
        },
        {
            key = "platform",
            label = "platform",
        },
        {
            key = "abi",
            label = "abi",
        },
        {
            key = "syntax",
            label = "syntax",
        },
        {
            key = "mode",
            label = "mode",
        },
    }

    for index, part in ipairs(parts) do
        if index > 1 then
            hud_text.append(
                line,
                " | ",
                "separator"
            )
        end

        append_target_part(
            line,
            targets,
            part.key,
            part.label
        )
    end

    local lines = { line }

    if type(targets.diagnostics) == "table" then
        for _, diagnostic in ipairs(
            targets.diagnostics
        ) do
            if type(diagnostic) == "table" then
                local message = nil

                if type(diagnostic.messages)
                    == "table"
                then
                    message =
                        diagnostic.messages.panel
                end

                message =
                    message
                    or diagnostic.message

                if type(message) == "string"
                    and message ~= ""
                then
                    table.insert(
                        lines,
                        hud_text.plain(
                            message,
                            "diagnostic"
                        )
                    )
                end
            end
        end
    end

    return lines
end


local function restore_focus(source_winid, fallback_winid, panel_position)
    local function do_restore()
        if is_valid_window(source_winid) then
            pcall(vim.api.nvim_set_current_win, source_winid)
            return
        end

        if is_valid_window(fallback_winid) then
            pcall(vim.api.nvim_set_current_win, fallback_winid)
            return
        end

        -- Last-resort directional fallback from the HUD panel.
        if panel_position == "left" then
            pcall(vim.cmd, "wincmd l")
        elseif panel_position == "right" then
            pcall(vim.cmd, "wincmd h")
        elseif panel_position == "top" then
            pcall(vim.cmd, "wincmd j")
        elseif panel_position == "bottom" then
            pcall(vim.cmd, "wincmd k")
        end
    end

    do_restore()
    vim.schedule(do_restore)
end

local function create_panel(config, source_winid, lines)
    if is_valid_window(panel_winid) and is_valid_buffer(panel_bufnr) then
        return
    end

    local fallback_winid = vim.api.nvim_get_current_win()
    local target_winid = source_winid

    if not is_valid_window(target_winid) then
        target_winid = fallback_winid
    end

    local bufnr = ensure_panel_buffer()
    local panel_position = get_panel_position(config)
    local panel_size = tostring(get_resolved_panel_size(config, panel_position, lines))

    -- Create the split from the source window, not from wherever Neovim happens to be.
    pcall(vim.api.nvim_set_current_win, target_winid)

    if panel_position == "left" then
        vim.cmd("noautocmd topleft vertical " .. panel_size .. "split")
    elseif panel_position == "right" then
        vim.cmd("noautocmd botright vertical " .. panel_size .. "split")
    elseif panel_position == "top" then
        vim.cmd("noautocmd topleft " .. panel_size .. "split")
    elseif panel_position == "bottom" then
        vim.cmd("noautocmd botright " .. panel_size .. "split")
    else
        vim.notify(
            "tracker_hud: invalid panel_position '" .. tostring(panel_position) .. "', falling back to right",
            vim.log.levels.WARN
        )

        panel_position = "right"
        panel_size = tostring(get_resolved_panel_size(config, panel_position, lines))
        vim.cmd("noautocmd botright vertical " .. panel_size .. "split")
    end

    panel_winid = vim.api.nvim_get_current_win()

    -- Put our scratch HUD buffer into the split.
    vim.api.nvim_win_set_buf(panel_winid, bufnr)

    vim.wo[panel_winid].number = false
    vim.wo[panel_winid].relativenumber = false
    vim.wo[panel_winid].signcolumn = "no"

    set_panel_statusline(config)


    if is_vertical_panel(panel_position) then
        vim.wo[panel_winid].winfixwidth = true
        vim.wo[panel_winid].winfixheight = false
        pcall(vim.api.nvim_win_set_width, panel_winid, tonumber(panel_size))
    else
        vim.wo[panel_winid].winfixwidth = false
        vim.wo[panel_winid].winfixheight = true
        pcall(vim.api.nvim_win_set_height, panel_winid, tonumber(panel_size))
    end

    restore_focus(source_winid, fallback_winid, panel_position)
end



local function append_line(
    lines,
    line_styles,
    line_spans,
    rendered,
    style
)
    local text = hud_text.to_text(rendered)

    table.insert(lines, text)

    if style then
        line_styles[#lines] = style
    end

    local spans = hud_text.spans(rendered)

    if #spans > 0 then
        line_spans[#lines] = spans
    end

    return #lines
end


local function build_tip_line()
    local line = hud_text.new()

    hud_text.append(
        line,
        "Tip:",
        "tip_label"
    )

    hud_text.append(
        line,
        " ",
        nil
    )

    hud_text.append(
        line,
        "Ctrl+w h/j/k/l",
        "key_hint"
    )

    hud_text.append(
        line,
        " to focus panel, ",
        "tip"
    )

    hud_text.append(
        line,
        "Enter",
        "key_hint"
    )

    hud_text.append(
        line,
        " to toggle, ",
        "tip"
    )

    hud_text.append(
        line,
        "Tab",
        "key_hint"
    )

    hud_text.append(
        line,
        " to jump when Show All is enabled.",
        "tip"
    )

    return line
end


local function build_status_value_line(
    label,
    value,
    value_style
)
    local line = hud_text.new()

    hud_text.append(
        line,
        label,
        "status_label"
    )

    hud_text.append(
        line,
        ":",
        "punctuation"
    )

    if value ~= nil
        and tostring(value) ~= ""
    then
        hud_text.append(
            line,
            " ",
            nil
        )

        hud_text.append(
            line,
            tostring(value),
            value_style or "status_value"
        )
    end

    return line
end


local function build_scope_lines_status(context)
    local line = hud_text.new()

    hud_text.append(
        line,
        "Current scope lines",
        "status_label"
    )

    hud_text.append(
        line,
        ":",
        "punctuation"
    )

    if context.start_line
        and context.end_line
    then
        hud_text.append(line, " ", nil)

        hud_text.append(
            line,
            tostring(context.start_line),
            "line_number"
        )

        hud_text.append(
            line,
            " - ",
            "separator"
        )

        hud_text.append(
            line,
            tostring(context.end_line),
            "line_number"
        )
    end

    return line
end


local function build_current_line_status(context)
    local line = hud_text.new()

    hud_text.append(
        line,
        "Current Line",
        "status_label"
    )

    hud_text.append(
        line,
        ":",
        "punctuation"
    )

    if context.cursor
        and context.cursor.line
    then
        hud_text.append(line, " ", nil)
        hud_text.append(line, "[", "punctuation")

        hud_text.append(
            line,
            tostring(context.cursor.line),
            "line_number"
        )

        hud_text.append(line, "]", "punctuation")
    end

    return line
end


local function build_control_line(section)
    local line = hud_text.new()

    local enabled =
        section.control_enabled == true

    hud_text.append(
        line,
        enabled and "[+]" or "[ ]",
        "control_marker"
    )

    hud_text.append(line, " ", nil)

    hud_text.append(
        line,
        section.control_label
            or section.title
            or "<control>",
        "control"
    )

    return line
end


local function build_section_header_line(section)
    local line = hud_text.new()
    local marker =
        section.expanded and "[-]" or "[+]"
    local fallback_title_style =
        section.title_style == "warning"
        and "warning_section_title"
        or "section_title"

    -- Core section identities remain colored regardless of the selected
    -- Inspect Mode; relevance still controls emphasis/intensity.
    local title_style = visual_language.section_title_style(
        section.id,
        fallback_title_style
    )

    hud_text.append(
        line,
        section.title or "<section>",
        title_style
    )

    hud_text.append(line, " ", nil)

    hud_text.append(
        line,
        marker,
        section.marker_style or "section_marker"
    )

    if section.active then
        hud_text.append(line, " ", nil)

        hud_text.append(
            line,
            "*",
            "active"
        )
    end

    if section.relevance then
        hud_text.set_relevance(
            line,
            section.relevance
        )
    end

    -- A root heading's colour is its stable SECTION identity, not the
    -- relevance of the source facts beneath it. Source relevance above still
    -- controls the marker and any other spans, but must not heavily mute
    -- unselected root titles. Selection adds its own focus underline/bar.
    if type(line.spans) == "table"
        and type(line.spans[1]) == "table"
    then
        line.spans[1].relevance = visual_language.section_heading_relevance(
            section.id,
            inspect_mode.get_mode()
        )
    end

    return line
end


local function section_header_line_style(section)
    if type(section) ~= "table" then
        return nil
    end

    -- Source relevance and Inspect selection are different signals.
    -- Source-relevant sections retain their "*" marker and focused facts.
    -- A whole root-header highlight must follow the selected Inspect Mode,
    -- rather than sticking to Scope Members because its owning scope
    -- contains the cursor (even when no specific member is selected).
    return visual_language.inspect_header_line_style(
        section.id,
        inspect_mode.get_mode()
    )
end


local function append_section_lines(
    lines,
    line_styles,
    line_spans,
    section
)
    if section.kind == "control" then
        append_line(
            lines,
            line_styles,
            line_spans,
            build_control_line(section),
            nil
        )

        panel_line_targets[#lines] = {
            kind = "control",
            id = section.id,
        }

        return
    end

    append_line(
        lines,
        line_styles,
        line_spans,
        build_section_header_line(section),
        section_header_line_style(section)
    )

    panel_line_targets[#lines] = {
        kind = "section",
        id = section.id,
    }

    if section.expanded then
        if section.lines
            and #section.lines > 0
        then
            for index, line_text in ipairs(
                section.lines
            ) do
                local target =
                    section.line_targets
                    and section.line_targets[index]
                    or nil

                local rendered = {
                    text = line_text,
                    spans = (
                        section.line_spans
                        and section.line_spans[index]
                    ) or {},
                }

                append_line(
                    lines,
                    line_styles,
                    line_spans,
                    rendered,
                    target and {
                        style = target.style,
                        relevance = target.relevance,
                    } or nil
                )

                if target then
                    panel_line_targets[#lines] =
                        target
                end
            end
        else
            local empty_line = hud_text.new()

            hud_text.append(
                empty_line,
                "  ",
                nil
            )

            hud_text.append(
                empty_line,
                section.empty_text
                    or "<empty>",
                "empty"
            )

            append_line(
                lines,
                line_styles,
                line_spans,
                empty_line,
                nil
            )
        end
    end

    append_line(
        lines,
        line_styles,
        line_spans,
        "",
        nil
    )
end


local function format_panel_lines(context, config)
    local line_styles = {}
    local line_spans = {}
    panel_line_targets = {}

    if not context or context.unavailable then
        local lines = {}

        append_line(
            lines,
            line_styles,
            line_spans,
            hud_text.plain(
                "Tracker HUD",
                "title"
            ),
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            hud_text.plain(
                context and context.label or "No Tree-sitter context available.",
                "muted"
            ),
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            build_tip_line(),
            nil
        )

        return lines, line_styles, line_spans
    end

    local lines = {}

    append_line(
        lines,
        line_styles,
        line_spans,
        hud_text.plain(
            "Tracker HUD",
            "title"
        ),
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        "",
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        build_tip_line(),
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        "",
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        build_scope_lines_status(context),
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        build_status_value_line(
            "Depth",
            context.depth or 0,
            "status_value"
        ),
        nil
    )

    append_line(
        lines,
        line_styles,
        line_spans,
        build_current_line_status(context),
        nil
    )

    local target_lines =
        build_target_lines(context.targets)

    if #target_lines > 0 then
        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        for _, target_line in ipairs(
            target_lines
        ) do
            append_line(
                lines,
                line_styles,
                line_spans,
                target_line,
                nil
            )
        end
    end

    -- Presentation is a read-only projection of the existing context.
    -- None of these views performs source parsing or semantic inference.
    local selected_presentation = presentation_mode.resolve(config)
    if selected_presentation == "learning"
        or selected_presentation == "diagram"
    then
        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        local overlay_lines
        if selected_presentation == "diagram" then
            overlay_lines = byte_diagram.rich_lines(
                learning_presenter.select_diagram_fact(context)
            )

            local persistent_lines = register_state_bank.rich_lines(
                learning_presenter.state_facts(context),
                context.cursor and context.cursor.line or nil
            )

            overlay_lines[#overlay_lines + 1] = ""
            for _, persistent_line in ipairs(persistent_lines) do
                overlay_lines[#overlay_lines + 1] = persistent_line
            end
        else
            overlay_lines = learning_presenter.lines(context)
        end

        for index, overlay_line in ipairs(overlay_lines) do
            local rendered = overlay_line
            if type(overlay_line) ~= "table" then
                rendered = hud_text.plain(
                    overlay_line,
                    index == 1 and "title"
                        or (selected_presentation == "diagram"
                            and "status_value" or "muted")
                )
            end

            append_line(
                lines,
                line_styles,
                line_spans,
                rendered,
                nil
            )
        end
    end

    append_line(
        lines,
        line_styles,
        line_spans,
        "",
        nil
    )

    local panel_width = resolved_panel_size

    if is_valid_window(panel_winid) then
        local ok, width =
            pcall(
                vim.api.nvim_win_get_width,
                panel_winid
            )

        if ok and width then
            panel_width = width
        end
    end

    local sections =
        hud_sections.build(context, {
            panel_width = panel_width,
            config = config,
            inspect_mode = inspect_mode.get_mode(),
        })

    for _, section in ipairs(sections) do
        append_section_lines(
            lines,
            line_styles,
            line_spans,
            section
        )
    end

    return lines, line_styles, line_spans
end


local function render_panel(context, config, source_winid)
    local lines, line_styles, line_spans =
        format_panel_lines(context, config)

    create_panel(config, source_winid, lines)
    set_panel_statusline(config)

    if not is_valid_buffer(panel_bufnr) then
        return
    end

    vim.bo[panel_bufnr].modifiable = true
    vim.api.nvim_buf_set_lines(panel_bufnr, 0, -1, false, lines)
    vim.bo[panel_bufnr].modifiable = false
    highlights.apply_styles(
        panel_bufnr,
        config,
        line_styles,
        line_spans
    )

    local panel_position = get_panel_position(config)
    restore_focus(source_winid, nil, panel_position)
end

function M.clear(config)
    -- An unavailable panel must not retain actionable analysis or row targets.
    -- Keep user expansion/Inspect preferences; only invalidate publication.
    last_context = nil
    last_config = nil
    last_source_winid = nil
    last_source_bufnr = nil
    last_source_tick = nil
    last_source_filetype = nil
    panel_line_targets = {}
    hud_nodes.select_source(nil)

    if is_valid_buffer(panel_bufnr) then
        local lines = {}
        local line_styles = {}
        local line_spans = {}

        append_line(
            lines,
            line_styles,
            line_spans,
            hud_text.plain(
                "Tracker HUD",
                "title"
            ),
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            hud_text.plain(
                "No active context.",
                "muted"
            ),
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            "",
            nil
        )

        append_line(
            lines,
            line_styles,
            line_spans,
            build_tip_line(),
            nil
        )

        vim.bo[panel_bufnr].modifiable = true

        vim.api.nvim_buf_set_lines(
            panel_bufnr,
            0,
            -1,
            false,
            lines
        )

        vim.bo[panel_bufnr].modifiable = false

        highlights.apply_styles(
            panel_bufnr,
            config or {},
            line_styles,
            line_spans
        )
    end
end


local function refresh_cursor_inspection(
    context,
    source_winid,
    config
)
    if type(context) ~= "table" or context.unavailable then
        return false
    end

    -- Cursor semantics and expansion state are intentionally independent.
    -- Moving the source cursor updates what the current occurrence means;
    -- <leader>t remains responsible only for revealing/collapsing targets.
    context.register_inspection = nil

    if inspect_mode.get_mode() ~= "registers"
        or not is_valid_window(source_winid)
    then
        return false
    end

    local bufnr = vim.api.nvim_win_get_buf(source_winid)

    if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
        return false
    end

    local cursor = vim.api.nvim_win_get_cursor(source_winid)

    return hud_sections.update_register_cursor_inspection({
        bufnr = bufnr,
        winid = source_winid,
        line = cursor and cursor[1],
        column = cursor and cursor[2],
        context = context,
        mode = "registers",
        config = config,
    })
end


function M.render(context, config, source_winid)
    config = config or {}
    hud_nodes.select_source(is_valid_window(source_winid)
        and vim.api.nvim_win_get_buf(source_winid) or nil)

    if type(context) == "table"
        and type(context.section_layout) == "table"
        and type(context.section_layout.order) == "table"
    then
        inspect_mode.set_modes(context.section_layout.order)
    end

    refresh_cursor_inspection(
        context,
        source_winid,
        config
    )

    last_context = context
    last_config = config
    last_source_winid = source_winid
    last_source_bufnr = is_valid_window(source_winid)
        and vim.api.nvim_win_get_buf(source_winid) or nil
    last_source_tick = is_valid_buffer(last_source_bufnr)
        and vim.api.nvim_buf_get_changedtick(last_source_bufnr) or nil
    last_source_filetype = is_valid_buffer(last_source_bufnr)
        and vim.bo[last_source_bufnr].filetype or nil

    render_panel(context, config, source_winid)
end


function M.close_panel()
    if is_valid_window(panel_winid) then
        pcall(vim.api.nvim_win_close, panel_winid, true)
    end

    if is_valid_buffer(panel_bufnr) then
        pcall(vim.api.nvim_buf_delete, panel_bufnr, { force = true })
    end

    panel_winid = nil
    panel_bufnr = nil
    resolved_panel_size = nil
end

function M.is_panel_buffer(bufnr)
    return is_valid_buffer(bufnr)
        and bufnr == panel_bufnr
end

function M.is_panel_window(winid)
    return is_valid_window(winid)
        and winid == panel_winid
end

local function apply_panel_size(panel_position, size)
    if not is_valid_window(panel_winid) then
        return false
    end

    local numeric_size = tonumber(size)

    if not numeric_size then
        return false
    end

    if is_vertical_panel(panel_position) then
        pcall(vim.api.nvim_win_set_width, panel_winid, numeric_size)
    else
        pcall(vim.api.nvim_win_set_height, panel_winid, numeric_size)
    end

    resolved_panel_size = numeric_size
    return true
end

function M.resize_panel(size, config, context)
    config = config or {}

    if not is_valid_window(panel_winid) then
        vim.notify("tracker_hud: panel is not open", vim.log.levels.WARN)
        return
    end

    local panel_position = get_panel_position(config)

    if size == "auto" then
        local lines = format_panel_lines(context, config)
        resolved_panel_size = calculate_auto_panel_size(config, panel_position, lines)
        apply_panel_size(panel_position, resolved_panel_size)
        return
    end

    local numeric_size = tonumber(size)

    if not numeric_size then
        vim.notify(
            "tracker_hud: invalid panel size '" .. tostring(size) .. "'",
            vim.log.levels.WARN
        )
        return
    end

    apply_panel_size(panel_position, numeric_size)
end

function M.get_panel_size()
    return resolved_panel_size
end


function M.reopen_panel()
    if is_valid_window(panel_winid) then
        pcall(vim.api.nvim_win_close, panel_winid, true)
    end

    panel_winid = nil
    resolved_panel_size = nil
end


function M.update_panel()
    if not publication_is_current() then
        return false
    end

    if not is_valid_window(panel_winid) or not is_valid_buffer(panel_bufnr) then
        return M.refresh()
    end

    local current_winid = vim.api.nvim_get_current_win()
    local panel_cursor = get_panel_cursor_location()

    refresh_cursor_inspection(
        last_context,
        last_source_winid,
        last_config or {}
    )

    local lines, line_styles, line_spans =
        format_panel_lines(last_context, last_config or {})

    vim.bo[panel_bufnr].modifiable = true
    vim.api.nvim_buf_set_lines(panel_bufnr, 0, -1, false, lines)
    vim.bo[panel_bufnr].modifiable = false
    highlights.apply_styles(
        panel_bufnr,
        last_config or {},
        line_styles,
        line_spans
    )
    set_panel_statusline(last_config or {})

    set_panel_cursor_location(panel_cursor)

    if is_valid_window(current_winid) then
        pcall(vim.api.nvim_set_current_win, current_winid)
    end

    return true
end


function M.cycle_inspect_mode()
    if last_context
        and type(last_context.section_layout) == "table"
        and type(last_context.section_layout.order) == "table"
    then
        inspect_mode.set_modes(last_context.section_layout.order)
    end

    local next_mode = inspect_mode.cycle_mode()

    if not next_mode then
        return false
    end

    M.update_panel()
    return true
end


local function build_source_inspect_request()
    local mode = inspect_mode.get_mode()
    local current_winid = vim.api.nvim_get_current_win()
    local current_bufnr = vim.api.nvim_get_current_buf()
    local cursor = vim.api.nvim_win_get_cursor(0)

    return mode, {
        bufnr = current_bufnr,
        winid = current_winid,
        line = cursor and cursor[1],
        column = cursor and cursor[2],
        context = last_context,
        mode = mode,
        config = last_config or {},
    }
end



function M.inspect_source_at_cursor()
    if not publication_is_current()
        or vim.api.nvim_get_current_win() ~= last_source_winid
        or vim.api.nvim_get_current_buf() ~= last_source_bufnr
    then
        return false
    end
    local mode, request = build_source_inspect_request()
    local result = hud_inspect.inspect(mode, request)

    if not result or result.ok ~= true then
        vim.notify(
            result and result.message or "tracker_hud: source inspect failed",
            vim.log.levels.INFO
        )
        return false
    end

    M.update_panel()

    local panel_line = find_panel_line_for_target_id(result.target_node_id)

    if panel_line then
        set_panel_cursor_location({
            line = panel_line,
            column = 0,
        })
    end

    if is_valid_window(last_source_winid) then
        pcall(vim.api.nvim_set_current_win, last_source_winid)
    end

    return true
end


function M.expand_all_members_in_scope()
    if not publication_is_current()
        or vim.api.nvim_get_current_win() ~= last_source_winid
        or vim.api.nvim_get_current_buf() ~= last_source_bufnr
    then
        return false
    end
    local mode, request = build_source_inspect_request()
    local result = hud_inspect.expand_all(mode, request)

    if not result or result.ok ~= true then
        vim.notify(
            result and result.message or "tracker_hud: expand all members in scope failed",
            vim.log.levels.INFO
        )
        return false
    end

    M.update_panel()

    local panel_line = find_panel_line_for_target_id(result.target_node_id)

    if panel_line then
        set_panel_cursor_location({
            line = panel_line,
            column = 0,
        })
    end

    if is_valid_window(last_source_winid) then
        pcall(vim.api.nvim_set_current_win, last_source_winid)
    end

    return true
end


function M.collapse_all_members_in_scope()
    if not publication_is_current()
        or vim.api.nvim_get_current_win() ~= last_source_winid
        or vim.api.nvim_get_current_buf() ~= last_source_bufnr
    then
        return false
    end
    local mode, request = build_source_inspect_request()
    local result = hud_inspect.collapse_all(mode, request)

    if not result or result.ok ~= true then
        vim.notify(
            result and result.message or "tracker_hud: collapse all members in scope failed",
            vim.log.levels.INFO
        )
        return false
    end

    M.update_panel()

    local panel_line = find_panel_line_for_target_id(result.target_node_id)

    if panel_line then
        set_panel_cursor_location({
            line = panel_line,
            column = 0,
        })
    end

    if is_valid_window(last_source_winid) then
        pcall(vim.api.nvim_set_current_win, last_source_winid)
    end

    return true
end


function M.refresh()
    if not publication_is_current() then
        return false
    end

    M.render(last_context, last_config or {}, last_source_winid)
    return true
end


function M.toggle_section_at_panel_cursor()
    local target = M.get_target_at_panel_cursor()

    if not target then
        return false
    end

    return M.toggle_target(target)
end


function M.get_target_at_panel_cursor()
    if not publication_is_current() or not is_valid_window(panel_winid) then
        return nil
    end

    local cursor = vim.api.nvim_win_get_cursor(panel_winid)
    local line_number = cursor[1]

    local target = panel_line_targets[line_number]
    if target then
        target_owners[target] = {
            bufnr = last_source_bufnr, winid = last_source_winid,
            tick = last_source_tick, filetype = last_source_filetype,
        }
    end
    return target
end


function M.jump_to_target_source(target)
    if not publication_is_current() or type(target) ~= "table"
        or not target_is_current(target)
    then
        return false
    end

    local winid, bufnr = last_source_winid, last_source_bufnr
    if not source_window_matches(winid, bufnr) then
        return false
    end

    local line = tonumber(target.source_line)
    local column = target.source_column == nil and 0
        or tonumber(target.source_column)
    if not line or line < 1 or line % 1 ~= 0
        or not column or column < 0 or column % 1 ~= 0
        or line > vim.api.nvim_buf_line_count(bufnr)
    then
        return false
    end
    local text = vim.api.nvim_buf_get_lines(bufnr, line - 1, line, true)[1]
    if not text or column > #text then
        return false
    end

    -- Focus may dispatch editor callbacks. Verify the intended source again
    -- before moving an explicit window, not whichever window became current.
    local focused = pcall(vim.api.nvim_set_current_win, winid)
    if not focused or not source_window_matches(winid, bufnr)
        or vim.api.nvim_get_current_win() ~= winid or not publication_is_current()
        or not target_is_current(target)
        or last_source_winid ~= winid or last_source_bufnr ~= bufnr
    then
        return false
    end

    local moved = pcall(vim.api.nvim_win_set_cursor, winid, { line, column })
    if not moved or not source_window_matches(winid, bufnr)
        or vim.api.nvim_get_current_win() ~= winid
    then
        return false
    end
    local actual = vim.api.nvim_win_get_cursor(winid)
    return actual[1] == line and actual[2] == column
end



function M.jump_to_target_source_at_panel_cursor()
    if not hud_controls.is_enabled("show_all_scope_members") then
        vim.notify(
            "tracker_hud: enable Show All Scope Members to jump to source rows",
            vim.log.levels.INFO
        )
        return false
    end

    local target = M.get_target_at_panel_cursor()

    if not target then
        return false
    end

    return M.jump_to_target_source(target)
end



function M.toggle_target(target)
    if not publication_is_current() or type(target) ~= "table"
        or not target.id or not target_is_current(target)
    then
        return false
    end

    local ok = false

    if target.kind == "section" then
        ok = hud_sections.toggle(target.id)
    elseif target.kind == "control" then
        ok = hud_controls.toggle(target.id)
    elseif target.kind == "node" then
        ok = hud_nodes.toggle(target.id)
    end

    if not ok then
        return false
    end

    M.update_panel()
    return true
end

return M
