-- Lua entry point: retain the established adapter contract and add bounded
-- lexical/occurrence coverage using existing declarative vocabulary.
local adapter = require("tracker_hud.adapters.lua.adapter")
local constructs = require("tracker_hud.adapters.construct_schema")
adapter.construct_specs.do_statement = constructs.rule("do_statement", "block", {
    language_term = "do", label = "Do",
    fields = {body = "body"},
    tokens = {start = "do", scope_close = "end"},
    scope = {kind = "lexical", affects_visibility = true, owns_members = true},
    markers = {required = {"start", "scope_close"}, total_required = 2},
})
-- Keep the established structural field-owner contract. Initializer lexical
-- lookup belongs to the independent source snapshot, not this descriptor.
-- Source-position IDs distinguish field occurrences without new declarations.
for _, spec in ipairs(adapter.scope_members.fields or {}) do
    if spec.syntax.node_type == "field" and spec.member.kind == "field" then
        spec.member.binding_identity = "source_position"
    end
end
require("tracker_hud.adapters.lua.source_context").register(adapter)
return adapter
