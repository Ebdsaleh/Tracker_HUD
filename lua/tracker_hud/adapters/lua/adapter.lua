-- lua/tracker_hud/adapters/lua/adapter.lua
--
-- Lua Tree-sitter adapter.
--
-- This file is the reference high-level-language adapter for Tracker_HUD.
--
-- Adapter rule:
--
--     Tree-sitter syntax comes first.
--
-- Every construct/member declaration starts by describing the exact
-- Tree-sitter syntax that Tracker_HUD consumes. Language-native meaning and
-- Tracker_HUD semantics are layered onto that syntax declaration.
--
--     syntax
--         exact Tree-sitter node / field / child / token relationships
--
--     construct
--         Tracker_HUD semantic identity plus Lua-native terminology
--
--     scope
--         scope behaviour created by the syntax construct
--
--     value
--         value semantics represented by the syntax construct
--
--     member
--         Scope Members semantics represented by matching syntax
--
-- Mutability is orthogonal:
--
--     binding
--         whether a binding/name may be rebound
--
--     state
--         whether an existing value may change internally
--
--     shape
--         whether members/fields may be added or removed
--
-- Adapters describe language facts. They are not linters or LSPs.

local scope_member_schema =
    require("tracker_hud.adapters.scope_member_schema")
local construct_schema =
    require("tracker_hud.adapters.construct_schema")

local M = {}

M.contract_version = 1


M.name = "lua"

M.filetypes = {
    "lua",
}


M.presentation = {
    sections = {
        order = {
            "scope",
            "scope_members",
            "warnings",
        },
    },
}


M.capabilities = {
    lexical_scopes = true,
    structural_scopes = true,
    members = true,
    values = true,
    source_jump = true,
}


M.construct_specs = {

    --------------------------------------------------------------------------
    -- Functions
    --------------------------------------------------------------------------

    ["function_declaration"] =
        construct_schema.rule(
            "function_declaration",
            "function",
            {
                language_term = "function",
                label = "Function",
                fields = {
                    name = "name",
                    parameters = "parameters",
                    body = "body",
                },
                tokens = {
                    start = "function",
                    local_prefix = "local",
                    args_open = "(",
                    args_close = ")",
                    scope_close = "end",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                value = {
                    kind = "function",
                    language_term = "function",
                    type_label = "function",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
                signature = {
                    strategy = "first_line",
                    name_pattern =
                        "^%s*function%s+([%w_%.:]+)",
                    local_name_pattern =
                        "^%s*local%s+function%s+([%w_%.:]+)",
                },
                markers = {
                    required = {
                        "start",
                        "args_open",
                        "args_close",
                        "scope_close",
                    },
                    optional = {
                        "local_prefix",
                    },
                    total_required = 4,
                },
            }
        ),


    ["function_definition"] =
        construct_schema.rule(
            "function_definition",
            "function",
            {
                language_term = "function",
                label = "Function",
                fields = {
                    parameters = "parameters",
                    body = "body",
                },
                tokens = {
                    start = "function",
                    args_open = "(",
                    args_close = ")",
                    scope_close = "end",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                value = {
                    kind = "function",
                    language_term = "function",
                    type_label = "function",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
                signature = {
                    strategy = "first_line",
                },
                markers = {
                    required = {
                        "start",
                        "args_open",
                        "args_close",
                        "scope_close",
                    },
                    total_required = 4,
                },
            }
        ),


    --------------------------------------------------------------------------
    -- Branches
    --------------------------------------------------------------------------

    ["if_statement"] =
        construct_schema.rule(
            "if_statement",
            "branch",
            {
                language_term = "if",
                label = "If",
                fields = {
                    condition = "condition",
                    consequence = "consequence",
                    alternative = "alternative",
                },
                children = {
                    alternatives = {
                        node_types = {
                            "elseif_statement",
                            "else_statement",
                        },
                        multiple = true,
                    },
                },
                tokens = {
                    start = "if",
                    branch_open = "then",
                    alternative_if = "elseif",
                    alternative = "else",
                    branch_close = "end",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                branch = {
                    grouped = true,
                    alternatives = {
                        {
                            syntax = {
                                node_type =
                                    "elseif_statement",
                            },
                            label = "Else-If",
                        },
                        {
                            syntax = {
                                node_type =
                                    "else_statement",
                            },
                            label = "Else",
                        },
                    },
                },
                markers = {
                    required = {
                        "start",
                        "branch_open",
                        "branch_close",
                    },
                    optional = {
                        "alternative_if",
                        "alternative",
                    },
                    total_required = 3,
                },
            }
        ),


    --------------------------------------------------------------------------
    -- Loops
    --------------------------------------------------------------------------

    ["for_statement"] =
        construct_schema.rule(
            "for_statement",
            "loop",
            {
                language_term = "for",
                label = "For",
                fields = {
                    clause = "clause",
                    body = "body",
                },
                children = {
                    clause = {
                        node_types = {
                            "for_generic_clause",
                            "for_numeric_clause",
                        },
                    },
                },
                tokens = {
                    start = "for",
                    loop_open = "do",
                    scope_close = "end",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                markers = {
                    required = {
                        "start",
                        "loop_open",
                        "scope_close",
                    },
                    total_required = 3,
                },
            }
        ),


    ["while_statement"] =
        construct_schema.rule(
            "while_statement",
            "loop",
            {
                language_term = "while",
                label = "While",
                fields = {
                    condition = "condition",
                    body = "body",
                },
                tokens = {
                    start = "while",
                    loop_open = "do",
                    scope_close = "end",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                markers = {
                    required = {
                        "start",
                        "loop_open",
                        "scope_close",
                    },
                    total_required = 3,
                },
            }
        ),


    ["repeat_statement"] =
        construct_schema.rule(
            "repeat_statement",
            "loop",
            {
                language_term = "repeat",
                label = "Repeat",
                fields = {
                    body = "body",
                    condition = "condition",
                },
                tokens = {
                    start = "repeat",
                    scope_close = "until",
                },
                scope = {
                    kind = "lexical",
                    affects_visibility = true,
                    owns_members = true,
                },
                markers = {
                    required = {
                        "start",
                        "scope_close",
                    },
                    total_required = 2,
                },
            }
        ),


    --------------------------------------------------------------------------
    -- Statements / operations
    --------------------------------------------------------------------------

    ["return_statement"] =
        construct_schema.rule(
            "return_statement",
            "return",
            {
                language_term = "return",
                label = "Return",
                children = {
                    values = {
                        node_type =
                            "expression_list",
                        optional = true,
                    },
                },
                tokens = {
                    start = "return",
                },
            }
        ),


    ["assignment_statement"] =
        construct_schema.rule(
            "assignment_statement",
            "assignment",
            {
                language_term =
                    "assignment",
                label = "Assignment",
                fields = {
                    operator = "operator",
                },
                children = {
                    names = {
                        node_type =
                            "variable_list",
                    },
                    values = {
                        node_type =
                            "expression_list",
                    },
                },
                tokens = {
                    operator = "=",
                },
            }
        ),


    ["function_call"] =
        construct_schema.rule(
            "function_call",
            "call",
            {
                language_term =
                    "function call",
                label = "Call",
                fields = {
                    name = "name",
                    arguments = "arguments",
                },
                value = {
                    kind = "call",
                    language_term =
                        "function call",
                    type_label = "call",
                },
            }
        ),


    --------------------------------------------------------------------------
    -- Scalar literals
    --------------------------------------------------------------------------

    ["string"] =
        construct_schema.rule(
            "string",
            "literal",
            {
                language_term = "string",
                label = "String",
                fields = {
                    start = "start",
                    content = "content",
                    finish = "end",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                value = {
                    kind = "scalar",
                    language_term = "string",
                    type_label = "string",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
            }
        ),


    ["number"] =
        construct_schema.rule(
            "number",
            "literal",
            {
                language_term = "number",
                label = "Number",
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                value = {
                    kind = "scalar",
                    language_term = "number",
                    type_label = "number",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
            }
        ),


    ["nil"] =
        construct_schema.rule(
            "nil",
            "literal",
            {
                language_term = "nil",
                label = "Nil",
                tokens = {
                    literal = "nil",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                value = {
                    kind = "scalar",
                    language_term = "nil",
                    type_label = "nil",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
            }
        ),


    ["true"] =
        construct_schema.rule(
            "true",
            "literal",
            {
                language_term = "boolean",
                label = "Boolean",
                tokens = {
                    literal = "true",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                value = {
                    kind = "scalar",
                    language_term = "boolean",
                    type_label = "boolean",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
            }
        ),


    ["false"] =
        construct_schema.rule(
            "false",
            "literal",
            {
                language_term = "boolean",
                label = "Boolean",
                tokens = {
                    literal = "false",
                },
                construct_mutability = {
                    state = "immutable",
                    shape = "fixed",
                },
                value = {
                    kind = "scalar",
                    language_term = "boolean",
                    type_label = "boolean",
                    mutability = {
                        state = "immutable",
                        shape = "fixed",
                    },
                },
            }
        ),


    --------------------------------------------------------------------------
    -- Tables
    --------------------------------------------------------------------------

    ["table_constructor"] =
        construct_schema.rule(
            "table_constructor",
            "table",
            {
                language_term = "table",
                label = "Table",
                children = {
                    fields = {
                        node_type = "field",
                        multiple = true,
                        optional = true,
                    },
                },
                tokens = {
                    open = "{",
                    close = "}",
                },
                construct_mutability = {
                    state = "mutable",
                    shape = "extensible",
                },
                scope = {
                    kind = "structural",
                    affects_visibility = false,
                    owns_members = true,
                },
                value = {
                    kind = "table",
                    language_term = "table",
                    type_label = "table",
                    mutability = {
                        state = "mutable",
                        shape = "extensible",
                    },
                },
            }
        ),

}


M.scope_members = {

    --------------------------------------------------------------------------
    -- Local declarations
    --------------------------------------------------------------------------

    declarations = {
        scope_member_schema.rule(
            "variable_declaration",
            "local",
            {
                children = {
                    names = {
                        node_type =
                            "variable_list",
                    },
                    values = {
                        node_type =
                            "expression_list",
                        optional = true,
                    },
                },
                tokens = {
                    declaration = "local",
                    operator = "=",
                },
                binding_mutability =
                    "mutable",
                binding_identity = "source_position",
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Assignments
    --------------------------------------------------------------------------

    assignments = {
        scope_member_schema.rule(
            "assignment_statement",
            "assignment",
            {
                children = {
                    names = {
                        node_type =
                            "variable_list",
                    },
                    values = {
                        node_type =
                            "expression_list",
                    },
                },
                fields = {
                    operator = "operator",
                },
                exclusions = {
                    ancestor_node_types = {
                        "variable_declaration",
                        "local_declaration",
                    },
                },
                tokens = {
                    operator = "=",
                },
                binding_mutability =
                    "mutable",
                -- Separate source-site occurrence IDs are required for two
                -- writes to the same name on one row. This keeps the member
                -- role 'assignment'; it does not declare a new local.
                binding_identity = "source_position",
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Parameters
    --------------------------------------------------------------------------

    parameters = {
        scope_member_schema.rule(
            "function_declaration",
            "parameter",
            {
                children = {
                    names = {
                        node_type =
                            "parameters",
                    },
                },
                fields = {
                    parameters =
                        "parameters",
                },
                binding_mutability =
                    "mutable",
            }
        ),

        scope_member_schema.rule(
            "function_definition",
            "parameter",
            {
                children = {
                    names = {
                        node_type =
                            "parameters",
                    },
                },
                fields = {
                    parameters =
                        "parameters",
                },
                binding_mutability =
                    "mutable",
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Functions
    --------------------------------------------------------------------------

    functions = {
        scope_member_schema.named(
            "function_declaration",
            "name",
            "function",
            {
                owner_scope =
                    "parent_lexical",
                binding_mutability =
                    "mutable",
            }
        ),

        scope_member_schema.named(
            "function_definition",
            nil,
            "function",
            {
                owner_scope =
                    "parent_lexical",
                binding_mutability =
                    "mutable",
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Loop variables
    --------------------------------------------------------------------------

    loops = {
        scope_member_schema.rule(
            "for_numeric_clause",
            "loop_variable",
            {
                language_term =
                    "loop variable",
                fields = {
                    name = "name",
                    operator = "operator",
                    start = "start",
                    finish = "end",
                    step = "step",
                },
                tokens = {
                    operator = "=",
                    separator = ",",
                },
                binding_mutability =
                    "conditional",
            }
        ),

        scope_member_schema.rule(
            "for_generic_clause",
            "loop_variable",
            {
                language_term =
                    "loop variable",
                children = {
                    names = {
                        node_type =
                            "variable_list",
                    },
                    values = {
                        node_type =
                            "expression_list",
                    },
                },
                tokens = {
                    iterator = "in",
                },
                binding_mutability =
                    "conditional",
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Return values
    --------------------------------------------------------------------------

    returns = {
        scope_member_schema.rule(
            "return_statement",
            "return_value",
            {
                language_term =
                    "return value",
                children = {
                    values = {
                        node_type =
                            "expression_list",
                        optional = true,
                    },
                },
                tokens = {
                    start = "return",
                },
            }
        ),
    },


    --------------------------------------------------------------------------
    -- Table fields
    --------------------------------------------------------------------------

    fields = {
        scope_member_schema.rule(
            "field",
            "field",
            {
                fields = {
                    name = "name",
                    operator = "operator",
                    value = "value",
                },
                tokens = {
                    operator = "=",
                },
                owner_scope =
                    "structural",
                binding_mutability =
                    "mutable",
            }
        ),
    },
}


return M



