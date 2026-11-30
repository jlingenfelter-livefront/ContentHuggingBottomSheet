# Documentation Comment Rules

Goal: help readers (humans and AI) understand code faster. Never write docs just to raise coverage.

Core test: write a doc comment only if it tells the reader something the name, signature and types don't. It earns its place in one of two ways:

1. **Hidden information:** side effects, threading rules, preconditions, invariants, failure modes, or the business reason behind the code.
2. **Body summary:** a one-line summary of a long or branchy body (~20+ lines) so the reader can skip reading it.

Comments explain why, never what the code does.

## What to document

- **Types:** almost always. One sentence on what the type is responsible for, plus any non-obvious collaborators, lifecycle or state machine (e.g. "items is only valid in `.loaded`").
- **Functions:** only when the body is long or branchy, it does network/disk I/O or touches shared state, it has a concurrency contract (cancellation, call order), its return or failure behavior isn't obvious, or it holds business logic the name doesn't show.
- **Properties:** almost never. Only when the comment adds an ownership contract, invariant or lifecycle that the type doesn't show. Bad: `/// Whether it's loading.` on `var isLoading: Bool`.
- **Public API of a reusable package/module:** full coverage. Document the type, every public function, and any `- Parameter` / `- Returns` / `- Throws` that isn't obvious, because consumers only see Quick Help.

## Format

- First line is a short summary of what the symbol does and why.
- Link symbols with ``` ``Symbol`` ```.
- Use `- Parameter` / `- Returns` / `- Throws` only when that item isn't obvious from its name and type.
- Keep comments terse.

## Existing comments

- A comment that only restates the name or type: delete it, don't rewrite it.
- A comment that is out of date: fix it, or delete it if the code already explains itself.
- If you're unsure whether a comment captures intent the code doesn't show: keep it or improve it.

## Lint rules

- Every `///` must sit directly above a declaration.
- Every `// TODO:` and `// FIXME:` needs a ticket reference, e.g. `// TODO: [ABC-123]`.

## Example

```swift
/// Drives the workout detail screen. Backed by ``WorkoutRepository``.
/// State flow: `.loading → .loaded → .error`; `items` is only valid in `.loaded`.
@MainActor @Observable final class WorkoutDetailViewModel {
    var isLoading: Bool  // no doc: the type already says it

    /// Reloads from the network and replaces `items`; falls back to the cache on failure.
    /// - Throws: `SyncError.unauthenticated` if the session expired.
    func refresh() async throws
}
```
