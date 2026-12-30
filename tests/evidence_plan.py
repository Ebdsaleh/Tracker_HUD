"""Explicit bounded evidence profiles; not the cumulative Windows batch."""
LUA_M1 = [
    "lua_m1_symbol_state_assignment_order_unit.lua",
    "lua_m1_same_line_assignment_order_smoke.lua",
    "lua_m1_live_table_assignment_parity_smoke.lua",
    "lua_same_line_binding_smoke.lua", "lua_loop_binding_smoke.lua",
    "lua_control_construct_maturity_smoke.lua", "lua_binding_oracle_maturity_smoke.lua",
    "adapter_contract_smoke.lua", "normalized_fact_contract_smoke.lua",
    "context_engine_construct_validation_smoke.lua",
    "scope_member_structural_value_regression.lua", "source_order_history_smoke.lua",
    "lua_m1_functional_flood_unit.lua", "lua_m1_functional_flood_parser.lua",
    "lua_m1_functional_flood_consumers.lua", "lua_m1_b02_parser.lua", "lua_m1_b02_consumers.lua",
]
CROSS_ADAPTER = [
    "analysis_snapshot_contract_smoke.lua",
    "scope_member_lifetime_shadow_provenance_smoke.lua",
    "scope_member_filtered_shadow_provenance_smoke.lua",
    "python_scope_member_same_scope_rebinding_smoke.lua", "python_scope_member_shadowing_smoke.lua",
    "python_source_owner_isolation_smoke.lua", "c_cpp_pointer_scope_member_identity_smoke.lua",
    "c_cpp_pointer_same_line_binding_identity_smoke.lua",
]
PROFILES = {
    "lua-m1": {"tests": LUA_M1, "parsers": ["lua"]},
    "lua-m1-cross": {"tests": LUA_M1 + CROSS_ADAPTER, "parsers": ["lua", "c", "cpp", "python"]},
}

# Actual parser-dependent controls belong to the profile that declares their
# prerequisites. They are retained, not silently skipped on a Lua-only host.
PARSER_REQUIREMENTS = {
    "analysis_snapshot_contract_smoke.lua": {"c", "cpp"},
    "scope_member_lifetime_shadow_provenance_smoke.lua": {"c"},
    "scope_member_filtered_shadow_provenance_smoke.lua": {"c"},
    "python_scope_member_same_scope_rebinding_smoke.lua": {"python"},
    "python_scope_member_shadowing_smoke.lua": {"python"},
    "python_source_owner_isolation_smoke.lua": {"python"},
    "c_cpp_pointer_scope_member_identity_smoke.lua": {"c", "cpp"},
    "c_cpp_pointer_same_line_binding_identity_smoke.lua": {"c", "cpp"},
}

def validate_profile(plan: dict) -> None:
    tests, parsers = plan["tests"], set(plan["parsers"])
    if not tests or len(tests) != len(set(tests)):
        raise ValueError("Empty/duplicate required evidence case ID")
    for test in tests:
        required = PARSER_REQUIREMENTS.get(test, {"lua"} if test.startswith("lua_") else set())
        if not required <= parsers:
            raise ValueError(test + ": undeclared required parser(s): " + ",".join(sorted(required - parsers)))
