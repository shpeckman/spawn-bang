# Changelog

## Unreleased

- `spawn!` options: `context:` (execution context), `exit:` (`:graceful` / `:immediate`), `on_error:` (handler instead of dying). Removed `same_thread:`. `spawn!` returns the `Fiber`.
- Add `Spawn::Group` and `Spawn.future`.
- Specs: skip `-Dpreview_mt` where the compiler no longer accepts it; cover the new API.

## 1.1.0

- Update for Crystal 1.21+ compatibility with execution contexts.
- Improve `make spec` test suite to test both Crystal 1.20 and 1.21 under various conditions.

## 1.0.0

- Initial release.