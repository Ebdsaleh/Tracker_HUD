-- lua/tracker_hud/sections/low_level/register_tree.lua
--
-- Builds display-ready tree nodes from collected register records.

local core = require("tracker_hud.core")
local lookup_tree = require("tracker_hud.sections.templates.lookup_tree")
local register_model = require("tracker_hud.sections.low_level.register_model")
local register_value_mask = require("tracker_hud.low_level.register_value_mask")

local M = {}


local function flow_details_enabled(opts)
    local config = type(opts) == "table"
        and opts.config
        or nil
    local visual_language = type(config) == "table"
        and config.visual_language
        or nil
    local flow = type(visual_language) == "table"
        and visual_language.flow
        or nil

    if type(flow) == "table" and flow.enabled == false then
        return false
    end

    return true
end


local function build_register_detail_node(register, detail_id, label, opts)
    return lookup_tree.new_detail_node(
        register,
        detail_id,
        label,
        opts
    )
end


local function append_metadata_detail(children, register, detail_id, key, value, opts)
    lookup_tree.add_detail(
        children,
        register,
        detail_id,
        key,
        value,
        opts
    )
end


local function build_value_flow_label(metadata, register)
    if not core.is_table(metadata)
        or not core.is_table(register)
    then
        return nil
    end

    local source_text = metadata.value_source_text
        or metadata.source_operand_text
        or metadata.source_operand

    local target_text = register.name

    if not core.is_non_empty_string(source_text)
        or not core.is_non_empty_string(target_text)
    then
        return nil
    end

    return tostring(source_text) .. " -> " .. tostring(target_text)
end


local function append_value_flow_detail(children, register, detail_id, metadata)
    append_metadata_detail(
        children,
        register,
        detail_id,
        "value flow",
        build_value_flow_label(metadata, register)
    )
end


local function lower_metadata_text(...)
    local parts = {}

    for _, value in ipairs({ ... }) do
        if core.is_non_empty_string(value) then
            table.insert(parts, value:lower())
        end
    end

    if #parts == 0 then
        return nil
    end

    return table.concat(parts, " ")
end


local function text_contains(text, needle)
    return type(text) == "string"
        and type(needle) == "string"
        and text:find(needle, 1, true) ~= nil
end


local function build_memory_address_mode_label(metadata)
    if not core.is_table(metadata) then
        return nil
    end

    local text = lower_metadata_text(
        metadata.address_role,
        metadata.memory_address_components,
        metadata.memory_address
    )

    if not text then
        return nil
    end

    if text_contains(text, "instruction pointer")
        or text_contains(text, "rip")
        or text_contains(text, "eip")
    then
        return "instruction-pointer-relative memory address"
    end

    if text_contains(text, "stack pointer")
        or text_contains(text, "rsp")
        or text_contains(text, "esp")
    then
        return "stack-pointer-relative memory address"
    end

    if text_contains(text, "frame pointer")
        or text_contains(text, "rbp")
        or text_contains(text, "ebp")
    then
        return "frame-pointer-relative memory address"
    end

    if text_contains(text, "index register") then
        return "base/index memory address"
    end

    if text_contains(text, "symbol")
        or text_contains(text, "rel ")
    then
        return "symbolic memory address"
    end

    if core.is_non_empty_string(metadata.memory_address) then
        return "memory address expression"
    end

    return nil
end


local function append_selected_memory_details(children, register, metadata)
    if not core.is_table(metadata) then
        return
    end

    append_metadata_detail(
        children,
        register,
        "focused-token",
        "focused token",
        metadata.focused_token
    )

    append_metadata_detail(
        children,
        register,
        "focused-token-kind",
        "focused token kind",
        metadata.focused_token_kind
    )

    append_metadata_detail(
        children,
        register,
        "containing-operand",
        "containing operand",
        metadata.containing_operand
    )

    append_metadata_detail(
        children,
        register,
        "containing-operand-kind",
        "containing operand kind",
        metadata.containing_operand_kind_label
            or metadata.containing_operand_kind
    )

    append_metadata_detail(
        children,
        register,
        "address-role",
        "address role",
        metadata.address_role
    )

    append_metadata_detail(
        children,
        register,
        "memory-address",
        "memory address",
        metadata.memory_address
    )

    append_metadata_detail(
        children,
        register,
        "memory-address-mode",
        "address mode",
        build_memory_address_mode_label(metadata)
    )

    append_metadata_detail(
        children,
        register,
        "memory-size",
        "memory size",
        metadata.memory_size
    )

    append_metadata_detail(
        children,
        register,
        "memory-components",
        "address components",
        metadata.memory_address_components
    )

    append_metadata_detail(
        children,
        register,
        "effective-target",
        "effective target",
        metadata.memory_effective_address_value
            or metadata.memory_effective_address
    )

    append_metadata_detail(
        children,
        register,
        "effective-target-status",
        "target certainty",
        metadata.memory_effective_address_status
    )

    append_metadata_detail(
        children,
        register,
        "effective-target-bits",
        "target width",
        metadata.memory_effective_address_bits
            and (
                tostring(metadata.memory_effective_address_bits)
                .. "-bit"
            )
            or nil
    )

    append_metadata_detail(
        children,
        register,
        "effective-target-wrapped",
        "target wrapped",
        metadata.memory_effective_address_wrapped
    )

    append_metadata_detail(
        children,
        register,
        "effective-target-reason",
        "target reason",
        metadata.memory_effective_address_reason
    )

    append_metadata_detail(
        children,
        register,
        "source-symbol",
        "source symbol",
        metadata.source_symbol_name
    )

    append_metadata_detail(
        children,
        register,
        "source-symbol-status",
        "source symbol certainty",
        metadata.source_symbol_status
    )

    append_metadata_detail(
        children,
        register,
        "symbol-machine-address",
        "symbol machine address",
        metadata.symbol_machine_address_value
            or metadata.symbol_machine_address
    )

    append_metadata_detail(
        children,
        register,
        "symbol-machine-address-status",
        "symbol machine address certainty",
        metadata.symbol_machine_address_status
    )

    append_metadata_detail(
        children,
        register,
        "next-instruction-address",
        "next instruction address",
        metadata.next_instruction_machine_address_value
            or metadata.next_instruction_machine_address
    )

    append_metadata_detail(
        children,
        register,
        "execution-status",
        "execution status",
        metadata.memory_execution_status
            or metadata.execution_status
    )
end


local function occurrence_targets_register(occurrence, register_id)
    if not core.is_table(occurrence)
        or not core.is_non_empty_string(register_id)
        or not core.is_table(occurrence.targets)
        or not core.is_table(occurrence.targets.state)
    then
        return false
    end

    for _, target_id in ipairs(occurrence.targets.state) do
        if target_id == register_id then
            return true
        end
    end

    return false
end


local function get_selected_source_metadata(context, register_id)
    if not core.is_table(context)
        or not core.is_table(context.register_inspection)
        or context.register_inspection.active ~= true
        or context.register_inspection.exact_occurrence ~= true
    then
        return nil
    end

    local occurrence = context.register_inspection.occurrence

    if not occurrence_targets_register(occurrence, register_id) then
        return nil
    end

    local metadata = core.is_table(occurrence.metadata)
        and occurrence.metadata
        or nil

    if not core.is_table(metadata)
        or not core.is_non_empty_string(metadata.value_source)
    then
        return nil
    end

    local source_role = type(metadata.source_role) == "string"
        and metadata.source_role:lower()
        or nil

    if not source_role or not source_role:match("^source") then
        return nil
    end

    return metadata
end


local function append_source_details(children, register, context, opts)
    local metadata = register.metadata or {}
    local selected_metadata = get_selected_source_metadata(
        context,
        register.id
    )

    if selected_metadata then
        append_metadata_detail(
            children,
            register,
            "selected-source",
            "selected source",
            selected_metadata.value_source
        )

        append_metadata_detail(
            children,
            register,
            "source-role",
            "source role",
            selected_metadata.source_role
        )

        append_selected_memory_details(
            children,
            register,
            selected_metadata
        )

        if flow_details_enabled(opts) then
            append_value_flow_detail(
                children,
                register,
                "selected-value-flow",
                selected_metadata
            )
        end

        return
    end

    -- Post-statement/state view: keep this deliberately compact. The
    -- register's own `role` line already says what happened (`written by mov`,
    -- `updated by xor`, etc.); this line only says where the value came from.
    append_metadata_detail(
        children,
        register,
        "value-source",
        "value source",
        metadata.value_source
    )

    append_selected_memory_details(
        children,
        register,
        metadata
    )

    if flow_details_enabled(opts) then
        append_value_flow_detail(
            children,
            register,
            "value-flow",
            metadata
        )
    end
end


local function alias_label(register, alias_name, alias_spec)
    local metadata = register.metadata or {}
    local written_alias = metadata.alias_written
    local label = alias_name

    if core.is_table(alias_spec) then
        if alias_spec.bits then
            label = label .. " : " .. tostring(alias_spec.bits) .. "-bit"
        end

        if alias_spec.offset then
            label = label .. " @" .. tostring(alias_spec.offset)
        end

        if core.is_non_empty_string(alias_spec.write_mode) then
            label = label .. " [" .. alias_spec.write_mode .. "]"
        end
    end

    local projected
    if written_alias == alias_name then
        if register.resolved == false then
            -- Never reuse the canonical fallback expression as an alias
            -- value. A complete proven alias slice can still be displayed.
            projected = register_value_mask.read_alias_value(register, alias_spec)
            label = label .. " = " .. (projected or "<unresolved>")
        elseif register.value ~= nil then
            label = label .. " = " .. tostring(register.value)
        end
    end

    return label, projected
end


local function build_alias_node(register, alias_name, alias_spec)
    if not core.is_table(register) or not core.is_non_empty_string(alias_name) then
        return nil
    end

    local label, projected = alias_label(register, alias_name, alias_spec)
    return {
        id = register.id .. ":alias:" .. alias_name,
        kind = "register_alias",
        label = label,
        projected_value = projected,

        -- Structured presentation facts. The HUD renderer can target each
        -- visible component without reparsing the label string.
        register = register,
        alias_name = alias_name,
        alias_spec = alias_spec,

        source_line = register.source_line,
        source_column = register.source_column or 0,
        source_start_line = register.source_start_line,
        source_start_column = register.source_start_column or 0,
        source_end_line = register.source_end_line,
        source_end_column = register.source_end_column or register.source_column or 0,
        children = {},
    }
end


local function append_alias_children(children, register)
    local metadata = register.metadata or {}
    local family = metadata.family

    if not core.is_table(family) or not core.is_table(family.aliases) then
        return
    end

    local order = family.alias_order or {}
    local used = {}

    for _, alias_name in ipairs(order) do
        local alias_spec = family.aliases[alias_name]
        local alias_node = build_alias_node(register, alias_name, alias_spec)

        if alias_node then
            table.insert(children, alias_node)
            used[alias_name] = true
        end
    end

    for alias_name, alias_spec in pairs(family.aliases) do
        if not used[alias_name] then
            local alias_node = build_alias_node(register, alias_name, alias_spec)

            if alias_node then
                table.insert(children, alias_node)
            end
        end
    end
end


local function get_inspection_role(context, register_id)
    if not core.is_table(context)
        or not core.is_table(context.register_inspection)
        or context.register_inspection.active ~= true
        or not core.is_table(context.register_inspection.roles)
    then
        return nil
    end

    return context.register_inspection.roles[register_id]
end


local function build_register_node(register, context, opts)
    if not core.is_table(register) then
        return nil
    end

    local children = {}

    append_alias_children(children, register)

    append_metadata_detail(
        children,
        register,
        "kind",
        "kind",
        register.kind or "<unknown>"
    )

    local inspection_role = get_inspection_role(
        context,
        register.id
    )

    append_metadata_detail(
        children,
        register,
        "role",
        "role",
        inspection_role
            or register.role
            or "<unknown>"
    )

    append_metadata_detail(
        children,
        register,
        "source",
        "source",
        register.source or "<unknown>"
    )

    append_source_details(children, register, context, opts)

    local metadata = register.metadata or {}

    if register.resolved == false then
        local partial = metadata.partial_value
        if register_model.unresolved_value_label(register) == "<partial>" then
            append_metadata_detail(children, register, "known-mask",
                "known mask", partial.known_mask)
            append_metadata_detail(children, register, "known-bits",
                "known bits", partial.known_value)
        end
        if register.value ~= nil then
            append_metadata_detail(children, register, "unresolved-input",
                "unresolved input", register.value, { detail_value_style = "unresolved" })
        end
    end

    if core.is_non_empty_string(metadata.raw_name)
        and metadata.raw_name ~= register.name
    then
        append_metadata_detail(
            children,
            register,
            "raw-name",
            "written alias",
            metadata.raw_name
        )
    end

    local node = lookup_tree.new_node(register, {
        kind = "register",
        label = register.label or tostring(register.name or "<unknown>"),
        children = children,
    })

    if not node then
        return nil
    end

    node.register = register

    return node

end


local function get_register_group(register)
    if not core.is_table(register)
        or not core.is_table(register.metadata)
        or not core.is_table(register.metadata.presentation_group)
    then
        return nil
    end

    return register.metadata.presentation_group
end


local function build_group_node(group)
    return {
        id = "register-group:" .. tostring(group.id),
        kind = "register_group",
        label = tostring(group.label or group.id or "Registers"),
        default_expanded = group.default_expanded ~= false,
        children = {},
    }
end


function M.build(registers, context, opts)
    local nodes = {}

    local active_group_id = nil
    local active_group_node = nil

    for _, register in ipairs(registers or {}) do
        local node = build_register_node(register, context, opts)

        if node then
            local group = get_register_group(register)

            if group then
                local group_id = tostring(group.id)

                if active_group_id ~= group_id then
                    active_group_id = group_id
                    active_group_node = build_group_node(group)

                    table.insert(nodes, active_group_node)
                end

                table.insert(active_group_node.children, node)
            else
                active_group_id = nil
                active_group_node = nil

                table.insert(nodes, node)
            end
        end
    end

    return nodes
end

return M
