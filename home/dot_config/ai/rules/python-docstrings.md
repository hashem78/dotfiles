# Python Docstrings

Applies to Python packages only. This is a strict rule, not a preference.

- **No module-level docstrings. Ever.** Do not open a `.py` file with a `"""..."""` summary of what
  the module does. The file name and its contents are the documentation. This is non-negotiable and
  applies even to "important" or entrypoint modules.
- **No docstring that restates the signature.** If the function/class/method name and its type hints
  already convey what a docstring would say, omit the docstring entirely. `def read(self, id) -> X |
  None` needs no `"""The X with this id, or None."""`. Delete it.
- **Only write a docstring when the behavior is genuinely obscure and needs explaining**: a subtle
  invariant, a vacuous-truth edge case, a cross-process/determinism caveat, an external-format
  constraint, a "MUST NOT" contract the type system can't express. When in doubt, leave it out.
- **Prefer a one-line `#` comment over a docstring** for a non-obvious "why" on a class/enum/field,
  since docstrings on those read as API-doc boilerplate. Reserve docstrings for the rare case where
  the explanation belongs to a callable's contract.
- **Never write multi-paragraph docstrings.** If an explanation needs more than one or two lines,
  it is either over-explaining (cut it) or it belongs in a design doc, not the source.
- **Exception: functional docstrings stay.** When a framework consumes the docstring as behavior
  (e.g. cyclopts/argparse/Click use it as `--help` text, FastAPI as endpoint description), it is UI,
  not pydoc. Keep those and write them as user-facing help.
- **Empty class bodies:** when removing a docstring leaves a class/function body empty (common for
  marker exceptions and Protocol methods), use `pass` or `...`, not a re-added docstring.

**Why:** the user finds auto-generated pydoc noise actively harmful. It restates what the code says,
rots independently of the code, and buries the rare comment that actually matters. Given 2026-07-29
after a sweep removing docstrings sprinkled across a Python package.

**How to apply:** default to writing no docstring in any Python package. Reach for one only when you
can name the specific obscure behavior it explains. This composes with and tightens
[[code-comments]] for Python specifically. Non-Python languages are unaffected by this rule.
