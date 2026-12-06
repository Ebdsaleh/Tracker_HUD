-- lua/tracker_hud/sections/low_level/register_model.lua
--
-- Register record construction and labeling.
--
-- This module owns the data shape for Registers. It does not analyze source
-- code and does not render HUD lines directly.

local core = require("tracker_hud.core")
local lookup_model = require("tracker_hud.sections.templates.lookup_model")

local M = {}


local register_kind_labels = {
    general = "general",
    pointer = "pointer",
    stack_pointer = "stack pointer",
    base_pointer = "base pointer",
    instruction_pointer = "instruction pointer",
    flags = "flags",
    floating_point = "floating point",
    vector = "vector",
    unknown = "unknown",
}


function M.get_kind_label(kind)
    if not core.is_non_empty_string(kind) then
        return nil
    end

    return register_kind_labels[kind] or kind
end


function M.normalize_name(name)
    if not core.is_non_empty_string(name) then
        return nil
    end

    return name:lower()
end


function M.resolve_alias(adapter, name)
    local normalized = M.normalize_name(name)

    if not normalized or not core.is_table(adapter) then
        return nil
    end

    -- Shared architecture profiles provide a precomputed O(1) alias map.
    -- Keep the original family scan for non-migrated custom/legacy adapters.
    if core.is_table(adapter.register_alias_index) then
        local indexed = adapter.register_alias_index[normalized]

        if not indexed then
            return nil
        end

        -- The previous scan returned a fresh wrapper on every call.
        -- Preserve that contract so callers cannot accidentally mutate
        -- the cached index; family/alias fact tables remain shared.
        return {
            canonical = indexed.canonical,
            family = indexed.family,
            alias = indexed.alias,
            alias_name = indexed.alias_name,
        }
    end

    for canonical, family in pairs(adapter.register_families or {}) do
        if core.is_table(family) and core.is_table(family.aliases) then
            local alias = family.aliases[normalized]

            if core.is_table(alias) then
                return {
                    canonical = family.canonical or canonical,
                    family = family,
                    alias = alias,
                    alias_name = alias.name or normalized,
                }
            end
        end
    end

    return nil
end


function M.family_for_register(adapter, name)
    local resolved = M.resolve_alias(adapter, name)

    if resolved then
        return resolved.family
    end

    local normalized = M.normalize_name(name)

    if normalized and core.is_table(adapter) then
        return (adapter.register_families or {})[normalized]
    end

    return nil
end


-- A write-mode qualifier describes architecture, not value certainty.
-- Preserve legacy/static records without an explicit resolved flag.
function M.unresolved_value_label(register)
    if not core.is_table(register) or register.resolved ~= false then
        return nil
    end
    local partial = (register.metadata or {}).partial_value
    if core.is_table(partial)
        and core.is_non_empty_string(partial.known_mask)
        and core.is_non_empty_string(partial.known_value)
    then
        return "<partial>"
    end
    return "<unknown>"
end


function M.build_label(register)
    if not core.is_table(register) then
        return ""
    end

    local name = register.name or "<unknown>"
    local value = register.value
    local kind_label = M.get_kind_label(register.kind)
    local metadata = register.metadata or {}
    local alias_written = metadata.alias_written
    local alias_spec = metadata.alias_spec

    local label = name

    if core.is_non_empty_string(kind_label) then
        label = "(" .. kind_label .. ") " .. label
    end

    local unresolved = M.unresolved_value_label(register)
    if unresolved then
        label = label .. " = " .. unresolved
    elseif value ~= nil then
        if core.is_non_empty_string(alias_written) and alias_written ~= name then
            label = label .. " (" .. alias_written .. " <- " .. tostring(value) .. ")"
        else
            label = label .. " = " .. tostring(value)
        end
    end

    if core.is_table(alias_spec) and core.is_non_empty_string(alias_spec.write_mode) then
        label = label .. " [" .. alias_spec.write_mode .. "]"
    end

    return label
end


function M.new(opts)
    opts = opts or {}

    local register = lookup_model.new(opts, "register")

    if not register then
        return nil
    end

    -- The generic lookup model predates explicit certainty. Preserve this
    -- register-only field for certainty-aware presenters without mutating
    -- the inference engine's facts.
    register.resolved = opts.resolved
    register.label = M.build_label(register)

    return register
end


function M.add(registers, seen, opts)
    local register = M.new(opts)

    if not register then
        return nil
    end

    return lookup_model.add(registers, seen, register)
end

return M
