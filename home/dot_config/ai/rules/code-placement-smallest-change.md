# Code Placement: Smallest Change, in What Exists

Applies to all projects and all languages, to production code and to tests.

- **Start from the smallest change that does what was asked.** Count the new files, types, beans, packages and PRs of a
  design before you write it. If one sentence can describe the task, the diff must have that size.
- **Find the home first.** Before you create a package, class, configuration class, bean, constant or file, open the
  neighbours and find two or three existing examples of the same kind of thing. Put the new code where they are, in their
  style (package, static or instance, getter convention, naming).
- **Find the mechanism first.** Before you build a wrapper, hook, util, predicate, config list or metric, search the
  package and the code of the owning team for one that does the job. Use it. A second mechanism beside an existing one is
  the most costly error.
- **Extend before you add.** Prefer one more condition on an existing branch to a new branch or method. Prefer the tool
  the class already has (`toBuilder`, an existing annotation, an existing interface) to a new one. Put a step in the
  method that already has the data.
- **Add no guard, default, null check, flag, constant, enum value or parameter that nothing needs now.** If you think one
  is necessary, prove it from the callers, or leave it out.
- **Rename nothing and widen nothing.** No bean, class or key rename that the task does not need. No package, caller or
  brand outside the request.
- **New code adds no second copy of a rule.** A copy that was there before the change is not part of the change.
- **Tests follow the same rule.** Add a test method to the test class that already covers the code. Use the fixtures,
  builders and mock helpers that the test class already has. Create a new test class only for a new production class, or
  when the existing test class cannot build the object under test.
- **New structure is correct when it is a contract.** A metric, a non-null rule, a model class that must grow, an explicit
  config field. Make it generic: no field, binding or class named after one region or one feature. State the reason in the
  spec or the PR description, in one sentence.
- **A generic analyzer comment ("extract a helper", "group the parameters") is not a reason for new structure.**

**Why:** reviewers repeatedly removed structure from first designs: a new package
or configuration class for one piece of code, a second mechanism beside an existing one, guards and defaults that no
caller needed, and scope wider than the request. Each case cost a review round or more, and the largest ones cost
cancelled reviews and discarded specs.

**How to apply:** before the first edit, write the list of new files and types and, for each, the existing place you
examined and why it does not fit. If you cannot give the reason, put the code there. Before a PR, read the diff for each
new guard, default and constant and remove each one that no caller needs. Composes with [[code-comments]].
