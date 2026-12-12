@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

rem Tracker_HUD cumulative ERIDU test runner.
rem Run from anywhere; the script changes to the repository root.
rem
rem Results are shown in the console and overwritten on each run at:
rem   %USERPROFILE%\Desktop\trackerHUD_test_results.txt
rem
rem MAINTENANCE RULE:
rem   Append each tranche's new tests to the END of the call list below.
rem   Preserve -u NONE for pure tests and normal Neovim for parser-backed tests.
rem   This runner is fail-fast: the first RED test stops the suite.

set "TRACKER_HUD_RESULTS=%USERPROFILE%\Desktop\trackerHUD_test_results.txt"
set "TRACKER_HUD_TEMP=%TEMP%\trackerHUD_test_output_%RANDOM%_%RANDOM%.txt"

if not exist "%USERPROFILE%\Desktop" (
    echo [FAIL] Desktop directory not found: "%USERPROFILE%\Desktop"
    exit /b 1
)

> "%TRACKER_HUD_RESULTS%" echo [Tracker_HUD] Test run started: %DATE% %TIME%
>> "%TRACKER_HUD_RESULTS%" echo [Tracker_HUD] Results file: %TRACKER_HUD_RESULTS%
>> "%TRACKER_HUD_RESULTS%" echo.

echo [Tracker_HUD] Results will be written to:
echo   %TRACKER_HUD_RESULTS%
echo.

pushd "%~dp0.."
if errorlevel 1 (
    echo [FAIL] Could not enter Tracker_HUD repository root.
    exit /b 1
)

echo [Tracker_HUD] Running 350 tests...
>> "%TRACKER_HUD_RESULTS%" echo [Tracker_HUD] Running 350 tests...
>> "%TRACKER_HUD_RESULTS%" echo.

call :run_none "tests/architecture_registry_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/architecture_alias_benchmark.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/section_inspect_colors_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_parser_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_source_directives_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_memory_observation_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_focus_regression.lua"
if errorlevel 1 goto :fail
call :run_none "tests/normalized_fact_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/presentation_modes_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/byte_diagram_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_alias_diagram_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/persistent_register_diagram_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/diagram_highlight_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/partial_value_mask_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_value_mask_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/x86_alias_write_state_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/diagram_mnemonic_persistence_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/architecture_target_overlay_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/architecture_register_roles_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/integer_value_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/wide_integer_inference_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/integer_width_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/x86_width_policy_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/x86_width_wrap_state_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/integer_operand_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/x86_immediate_policy_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/effect_semantic_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/x86_immediate_interpretation_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/x86_alias_read_state_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_address_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_adapter_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_memory_structure_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/test_runtime_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_access_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_memory_access_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/effective_address_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_effective_address_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/address_size_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/x86_address_size_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_symbol_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_source_symbol_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_address_prefix_probe.lua"
if errorlevel 1 goto :fail
call :run_none "tests/machine_address_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_address_prefix_semantics_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_machine_address_evidence_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_address_prefix_relative_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_source_evidence_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_inspect_memory_target_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_instruction_relative_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_source_fact_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_source_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/operand_metadata_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_source_occurrence_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_source_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_index_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_source_metadata_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/line_summary_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_effect_index_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_effect_index_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_event_index_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_instruction_event_index_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_effect_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_effect_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/effect_match_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_effect_match_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_source_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_stack_effects_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_stack_register_carry_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_read_depth_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_boundary_effects_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_event_collection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/syntax_spec_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_syntax_spec_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_parser_dispatch_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_instruction_parser_dispatch_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_primitives_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_primitives_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/branch_presentation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_branch_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/construct_spec_validation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_construct_validation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/construct_source_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_construct_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/construct_parser_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_construct_parser_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_state_read_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_state_read_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_value_policy_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_value_policy_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_processing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_processing_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_value_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_value_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_effect_match_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_stack_effect_match_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_fact_builder_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_fact_builder_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_state_write_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_state_write_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_event_fact_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_instruction_event_fact_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_effect_apply_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_effect_apply_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_stack_effect_apply_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_register_context_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_boundary_register_context_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_apply_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_apply_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_address_evaluator_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_memory_address_evaluator_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/rule_syntax_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_rule_syntax_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_selection_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_selection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_source_discovery_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_memory_source_discovery_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_source_discovery_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_source_discovery_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_boundary_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/instruction_event_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_instruction_event_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/stack_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_stack_effect_pipeline_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_facade_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_profile_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_profile_report_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_profile_command_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_performance_baseline_sample_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_context_profile_subphases_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/relative_address_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/treesitter_field_access_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_replay_session_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_register_effect_replay_parity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_register_replay_session_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_boundary_register_replay_parity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_boundary_replay_wiring_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_configuration_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_adapter_configuration_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/memory_address_replay_session_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_memory_replay_parity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/register_effect_prepared_source_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/context_engine_register_source_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/asm_context_configure_profile_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/treesitter_warning_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_authoring_starter_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_external_discovery_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/adapter_grammar_inspection_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/adapter_readiness_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/lua_python_parser_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_import_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_parameter_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_for_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_with_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_named_expression_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_lambda_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_structural_block_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_match_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_type_alias_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_nested_structural_ownership_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_structural_member_tree_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_structural_member_render_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/scope_member_structural_value_regression.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_structural_member_controls_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_structural_member_show_all_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_binding_scope_modifier_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_assignment_destructuring_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_exception_alias_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_comprehension_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_type_parameter_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_annotation_nonlocal_isolation_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_annotation_global_isolation_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_annotation_class_namespace_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_nested_annotation_class_namespace_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_nearest_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_class_parent_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_global_redirect_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_nonlocal_redirect_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_shadowing_show_all_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/python_scope_member_same_scope_rebinding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/lua_loop_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/cpp_range_for_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_for_loop_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/cpp_for_loop_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_pairing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_assignment_pairing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_function_scope_pairing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_block_shadow_pairing_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_outer_assignment_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_parameter_assignment_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/cpp_pointer_lambda_parameter_assignment_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/c_cpp_pointer_for_initializer_scope_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimensions_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimensions_resolution_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_standard_dimension_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_standard_directive_resolution_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_cache_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_availability_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_availability_resolution_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_core_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_core_parser_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/cpp_lambda_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_generic_availability_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_availability_explicit_set_atomicity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_compatibility_mixed_explicit_sets_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_availability_duplicate_canonical_set_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_availability_dense_list_shape_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_normalized_uniqueness_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_supported_list_shape_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_alias_target_integrity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_default_integrity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_name_whitespace_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/adapter_target_dimension_key_integrity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_range_for_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_co_return_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_alias_declaration_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_alias_scope_member_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_lambda_scope_member_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_concept_definition_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_concept_scope_member_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_requires_expression_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_requires_parameter_scope_member_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_requires_clause_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_module_declaration_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_import_declaration_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_export_declaration_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_global_module_fragment_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_private_module_fragment_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_explicit_object_parameter_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_static_assert_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_structured_binding_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_structured_binding_scope_member_standard_compatibility_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_structured_binding_range_for_scope_member_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_nested_structured_binding_scope_member_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_named_builder_syntax_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_for_declaration_role_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_nested_for_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_same_name_for_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_lifetime_shadow_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_historical_shadow_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_filtered_shadow_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_initialized_binding_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_initialized_binding_isolation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_structured_binding_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_range_for_binding_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_initialized_binding_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_mixed_binding_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_definition_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_array_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_mixed_pointer_array_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_lvalue_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_recursive_single_child_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_lambda_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_alternative_parent_paths_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_mixed_lambda_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_lambda_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_decorated_defaulted_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_rvalue_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_scope_member_target_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_generic_target_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_rvalue_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/scope_member_conditional_field_paths_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_nested_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_nested_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_deep_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_deep_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_parenthesized_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_parenthesized_reference_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_named_parameter_pack_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_generic_lambda_parameter_pack_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_abbreviated_function_pack_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_placeholder_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_defaulted_placeholder_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_decorated_placeholder_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_typed_lambda_parameter_pack_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_constrained_placeholder_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_constrained_defaulted_pack_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_qualified_constraint_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_qualified_defaulted_pack_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_templated_constraint_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/cpp_explicit_object_parameter_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_lineage_barrier_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_producer_expression_boundary_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_parenthesized_producer_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_scope_member_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_context_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_same_line_lifetime_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_same_line_binding_identity_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_memory_context_profile_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_pointer_predecessor_workload_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_order_history_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_source_prefix_cache_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_incremental_discovery_frontier_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_incremental_discovery_context_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_incremental_discovery_cost_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_discovery_snapshot_sharing_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_future_dispatch_cutoff_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_discovery_campaign_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_source_predecessor_evidence_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_source_relation_presentation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_source_relation_events_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_relation_review_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_relation_review_integration_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_snapshot_contract_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_capture_bridge_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_export_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_scope_capture_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_high_level_capture_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/analysis_low_level_capture_smoke.lua"
if errorlevel 1 goto :fail
call :run_config "tests/analysis_capture_command_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_session_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_range_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_word_range_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_cooperative_range_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_recorder_performance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_session_publication_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_record_command_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_record_integration_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/diagnostic_reliability_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/diagnostic_baseline_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/python_current_annotation_projection_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/high_level_diagnostic_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_global_symbol_regression_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_live_lineage_diagnostic_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/c_cpp_declaration_diagnostic_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_live_register_stack_diagnostic_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_live_boundary_diagnostic_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/boundary_key_certainty_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_window_lifecycle_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_buffer_lifecycle_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_tree_isolation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/source_availability_lifecycle_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/live_section_presentation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_live_diagram_presentation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/asm_live_tree_presentation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/python_inert_events_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/lua_same_line_binding_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/python_source_owner_isolation_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/analysis_envelope_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/dependency_provenance_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/windows_profile_publication_smoke.lua"
if errorlevel 1 goto :fail
call :run_none "tests/python_model_grammar_matrix_smoke.lua"
if errorlevel 1 goto :fail

echo [GREEN] Tracker_HUD test suite passed: 350/350
>> "%TRACKER_HUD_RESULTS%" echo [GREEN] Tracker_HUD test suite passed: 350/350
echo.
echo [Tracker_HUD] Results saved to:
echo   %TRACKER_HUD_RESULTS%
del /q "%TRACKER_HUD_TEMP%" >nul 2>&1
popd
exit /b 0

:run_none
echo [TEST] %~1
>> "%TRACKER_HUD_RESULTS%" echo [TEST] %~1
nvim --headless -u NONE -c "lua local ok, err = pcall(vim.cmd, 'luafile ' .. vim.fn.fnameescape([[%~1]])); if not ok then io.stderr:write(tostring(err) .. string.char(10)); vim.cmd('cquit 1') end" -c "qa!" > "%TRACKER_HUD_TEMP%" 2>&1
set "TEST_EXIT=%errorlevel%"
type "%TRACKER_HUD_TEMP%"
type "%TRACKER_HUD_TEMP%" >> "%TRACKER_HUD_RESULTS%"
if not "%TEST_EXIT%"=="0" exit /b %TEST_EXIT%
exit /b 0

:run_config
echo [TEST] %~1
>> "%TRACKER_HUD_RESULTS%" echo [TEST] %~1
nvim --headless -c "lua local ok, err = pcall(vim.cmd, 'luafile ' .. vim.fn.fnameescape([[%~1]])); if not ok then io.stderr:write(tostring(err) .. string.char(10)); vim.cmd('cquit 1') end" -c "qa!" > "%TRACKER_HUD_TEMP%" 2>&1
set "TEST_EXIT=%errorlevel%"
type "%TRACKER_HUD_TEMP%"
type "%TRACKER_HUD_TEMP%" >> "%TRACKER_HUD_RESULTS%"
if not "%TEST_EXIT%"=="0" exit /b %TEST_EXIT%
exit /b 0

:fail
rem A failed registration must propagate nonzero even after reporting/cleanup.
echo [RED] Tracker_HUD test suite stopped on failure.
>> "%TRACKER_HUD_RESULTS%" echo [RED] Tracker_HUD test suite stopped on failure.
echo.
echo [Tracker_HUD] Results saved to:
echo   %TRACKER_HUD_RESULTS%
del /q "%TRACKER_HUD_TEMP%" >nul 2>&1
popd
exit /b 1
