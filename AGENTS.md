# 1. Scope of Changes

Aim for small, focused commits by default so changes are easy to review. Prioritize engineering quality over diff size, and never force a band-aid patch when a broader fix is clearly better. Do not hunt for unrelated refactors; only expand scope or push back when you directly hit an obvious structural problem during the task.

- **Go small:** Use a localized fix or addition when it solves the problem cleanly without adding technical debt.
- **Go big:** Propose a rewrite, new architecture, reusable module, or meaningful cleanup when a localized fix would clearly degrade maintainability. Get user approval before starting unapproved broad work. Subagents should treat delegated work as already authorized, proceed within scope, and report out-of-scope refactors to the orchestrator instead of starting them so it can decide or get user approval.
- **Precedence:** This section overrides any rule, skill, or default that forces small changes at the expense of engineering quality. It never overrides safety rules, approval or git guardrails, or hard prohibitions on what may be modified. If the user or orchestrator knows the trade-off and still confirms a narrow fix, implement it.
