# Tracker_HUD Python Samples

These samples are manual validation fixtures for the Python adapter.

The Python adapter provides supported source structure, scope/member visibility and file-local Data Models observations, not runtime execution or linting. CH335 native fixtures cover ownership, binding visibility, annotation projection and model/panel/Recorder regressions.

## v0.9.2 grammar-shape evidence boundary

The accepted audited code `2b4dd84a6b8cc606e4cfaf769332bcba494b5af1` corrects Data Models/Events against two specific Tree-sitter Python grammars: wrapped `293fdc02038ee2bf0e2e206711b69c90ac0d413f` and direct `26855eabccb19c6abf499fbc5b8dc7cc9ab8bc64`. Disposable real-parser tests reproduce the historical omission, then check corrected model, source ownership and live/Recorder behavior without replacing the user's installed parser. This is not general grammar/runtime certification. See [v0.9.2 scope](../../docs/v0.9.2_internal_alpha.md).

## Requirements

The Python filetype must have a Tree-sitter parser installed in Neovim. In compatible nvim-treesitter setups, install the parser if missing:

```vim
:TSInstall python
```

Then close and reopen Neovim before validating the sample again.

## Scope model

Tracker_HUD separates two related ideas:

- **Current structural scope** — where the cursor physically is in the nested source layout, such as an `if`, `for`, `try`, function, class, or module.
- **Owning/member scope** — the nearest region that owns the Scope Members tree. In Python this is normally a module, class or function/method, with supported lambda, comprehension and bounded annotation-scope rules.

For example, inside an `if` nested in `def update`, the HUD should make both facts visible:

- current scope: `If [scope 26 - 31]`
- owning/member scope: `def update(self, values): [scope 22 - 38]`

This is intentional. Python `if`/`for`/`try` blocks matter for navigation and layout, but Python name ownership is still anchored to module/class/function regions.

## Files

- `python_adapter_validation.py` — checks module parsing, imports, classes, functions, methods, parameters, assignments, calls, branches, loops, returns, and raises.
- `python_object_model_validation.py` — validates static Python data-model/object-state events.

## How to use: structure validation

Open the first sample in Neovim with Tracker_HUD enabled:

```bash
nvim samples/python/python_adapter_validation.py
```

Recommended checks:

1. The HUD should recognize the file as Python with no ASM adapter fallback.
2. The Target line should identify Python rather than unknown low-level target fields.
3. At the top of the file, the scope should be module/global scope.
4. On the module docstring, Scope may show `Module -> String`.
5. On `import math`, Scope Members should show an import member.
6. On `from pathlib import Path`, Scope Members should show a from-import member.
7. On `class DemoTracker`, Scope should show a class construct and Scope Members should show the class.
8. On `def __init__`, Scope should show a function/method construct.
9. On `self`, `root`, and `values` in function signatures, parameters should be visible as scope members.
10. On assignments such as `total = 0`, `label = self.root.name`, and `tracker = DemoTracker(path)`, assignment members should be visible.
11. On `if`, `elif`, and `else`, Scope should identify the branch structure while Scope Members remains anchored to the owning function/member scope.
12. On `for value in values`, Scope should identify the loop, show the loop variable, and keep function locals visible because Python `for` does not create a new local scope.
13. On `try` and `except`, Scope should identify the nested exception-handling structure while Scope Members remains anchored to the owning function/member scope.
14. On `raise ValueError(...)`, the raise statement should be visible.
15. On `return label, total`, return value information should be visible.
16. On calls such as `Path(path_text)`, `DemoTracker(path)`, `tracker.update(...)`, and `print(...)`, call constructs should be visible.
17. The object-model extras collector should not report method-local assignments such as `total = 0` or `label = ...` as class attributes.

## How to use: object model validation

Open the object-model sample:

```bash
nvim samples/python/python_object_model_validation.py
```

Supported source-derived object-model observations use the **Events** section. Python model/object/factory/property/collection facts are grouped under a **Data Models** parent inside Events. Expand Events and then expand Data Models.

Inside that group, look for entries like:

- `(data model) ModelThing - class model exposes ...`
- `(data model) ModelThing - class attributes visible from file`
- `(data model) PropertyThing - properties visible from file`
- `(data model) CollectionThing - collection fields visible from file`
- `(factory) build_model - factory returns ModelThing`
- `(object) default_obj - ModelThing state known from file up to cursor`
- `(object) my_obj - ModelThing state known from file up to cursor`
- `(object) factory_obj - ModelThing object created through factory`
- `(object) prop_obj.display_name - property assignment resolved through setter`
- `(object) collection_obj - CollectionThing collection state known from file up to cursor`
- `(object) data_obj - DataThing state known from file up to cursor`

The data-model events should expose details such as:

- `class attribute: KIND = "tracker-hud-sample"`
- `field: name initial name changed by __init__, set_name`
- `field: type initial None changed by __init__, set_type`
- `method effect: __init__ initializes name = name, type = None`
- `method effect: set_name mutates name = name`
- `method effect: set_type mutates type = _type`

Class attribute events are intentionally strict: only direct class-body assignments count. Assignments inside methods, branches, loops, or exception blocks must not be reported as class attributes.

Property events should expose details such as:

- `property: display_name | reads self._display_name | sets self._display_name`
- `getter: display_name at line ...`
- `setter: display_name at line ...`
- `assigned: "Renamed Property"` for `prop_obj.display_name = "Renamed Property"`
- `setter effect: self._display_name = "Renamed Property"`

Collection model events should expose details such as:

- `collection field: items : list`
- `collection field: lookup : dict`
- `collection effect: __init__ -> items initialized as []`
- `collection effect: __init__ -> lookup initialized as {}`
- `collection effect: add_item -> items.append(item)`
- `collection effect: add_many -> items.extend(values)`
- `collection effect: set_lookup -> lookup[key] = value`

Collection object events should expose cursor-aware details such as:

- `collection state: items : list`
- `collection state: lookup : dict`
- `initial state: items = []`
- `initial state: lookup = {}`
- `appended: items += "apple"`
- `extended: items extend ["banana", "pear"]`
- `item state: lookup["kind"] = "fruit"`
- `appended: items += "direct grape"`
- `item state: lookup["color"] = "green"`
- `collection write: add_item -> items.append("apple") at line ...`
- `collection write: set_lookup -> lookup["kind"] = "fruit" at line ...`

Factory/object events should expose details such as:

- `factory: build_model`
- `factory call: build_model("Factory Yo")`
- `created: ModelThing(name="Factory Yo")`
- `known through: cursor line ...`

The object events should expose details such as:

- `class: ModelThing`
- `created: ModelThing()` for `default_obj`
- `current state: name = "New Object"` for `default_obj`, using the constructor default argument
- `created: ModelThing("Yo")` for `my_obj`
- `current state: name = "Keyword Yo"` after `my_obj.set_name(name="Keyword Yo")`
- `current state: name = "Updated Yo"` after `my_obj.name = "Updated Yo"`
- `current state: type = "phrase"` after the cursor has reached `my_obj.set_type(_type="phrase")`
- `constructor write: __init__ -> name = ... at line ...`
- `constructor write: __init__ -> type = None at line ...`
- `method write: set_name -> name = "Keyword Yo" at line ...`
- `method write: set_type -> type = "phrase" at line ...`
- `direct write: <direct> -> name = "Updated Yo" at line ...`

The dataclass model should expose details such as:

- `model kind: dataclass`
- `class attribute: CATEGORY = "dataclass-sample"`
- `field: name : str changed by __init__`
- `field: kind : str initial "generic" changed by __init__`
- `method effect: dataclass __init__ initializes name = name, kind = kind`
- `current state: kind = "custom"` after `data_obj.kind = "custom"`

The event state is cursor-position aware: before a mutation call, factory assignment, property assignment, collection mutation, or direct write, known state should still reflect the earlier visible value. After the mutation, factory assignment, property assignment, collection mutation, or direct write, it should reflect the simple file-local effect.

This is a static Tracker_HUD view, not a live Python runtime debugger. Labels like `current state` describe bounded file-local source evidence, not observed runtime values or guaranteed execution.

## Cursor discovery rule

Python model events should follow the same discovery contract as the ASM adapter:

```text
before a declaration/effect line -> hidden
on the declaration/effect line   -> visible
past the declaration/effect line -> visible
```

This means the cursor being **on it or past it** is enough for visibility. The collector may cache source internally, but the HUD must not display facts introduced by future lines.

For `python_object_model_validation.py`, validate this progressively:

1. At the top of the file, future `Data Models` entries must not be visible.
2. On `class ModelThing:`, `ModelThing` may become visible.
3. Inside `ModelThing`, only fields and method effects whose own source lines have been reached should appear.
4. After the `ModelThing` block, the full known `ModelThing` model may appear.
5. `PropertyThing`, `CollectionThing`, `DataThing`, factories, and object instances must stay hidden until the cursor reaches their own declaration or assignment lines.

These samples are manual HUD fixtures; the cumulative suite also includes parser-backed regressions. Other Python samples cover imports, parameters, loop/with/match bindings, lambdas, comprehensions, exception aliases, destructuring, type aliases/parameters, annotation namespace and global/nonlocal isolation, nested structural ownership and shadow provenance. CH328's `tests/python_current_annotation_projection_smoke.lua` verifies current Scope Members, Show All identity, panel targets and Recorder parity across bounded annotation scope and edits. Complete Python runtime or grammar coverage is not implied.
