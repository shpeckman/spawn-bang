# spawn-bang

Crystal shard: `spawn!` is `spawn` that terminates the process with exit status 1 when the fiber raises an unhandled exception. Also provides `Spawn::Group` (wait for fibers, re-raise first error) and `Spawn.future` (fiber result as a future).

## Install

```yaml
dependencies:
  spawn-bang:
    github: shpeckman/spawn-bang
```

`shards install`, then `require "spawn-bang"`. No dependencies beyond the stdlib (`wait_group`).

## API

- `spawn!(*, name : String? = nil, context : Spawn::Context? = nil, exit : Spawn::Exit = :graceful, on_error : (Exception ->)? = nil, &block) : Fiber`
- `spawn! call(args...), name:, context:, exit:, on_error:` — macro; evaluates *call*'s arguments in the calling fiber at spawn time, then calls in the new fiber. Passing a call *and* a block is a compile error.
- `Spawn::Exit::Graceful` — `exit(1)`, runs `at_exit` handlers. `Spawn::Exit::Immediate` — `LibC._exit(1)`, skips `at_exit` handlers and unflushed IO (the error report itself is flushed first).
- `Spawn::Group.new`, `#spawn(*, name : String? = nil, context : Spawn::Context? = nil, &block) : Fiber`, `#wait : Nil`, `Spawn::Group.wait(& : Spawn::Group ->) : Nil`.
- `Spawn.future(*, name : String? = nil, context : Spawn::Context? = nil, &block : -> T) : Spawn::Future(T)`, `Spawn::Future#get : T`, `#done? : Bool`.
- `Spawn::Context` — alias for `Fiber::ExecutionContext`, or `Nil` without execution contexts.

## Output and errors

On an unhandled exception without `on_error`, STDERR receives:

```
Unhandled exception in spawn!: <message> (<Class>)
  from <backtrace>
spawn!: Fatal. Dying...
```

then the process exits with status 1. Stdout gets nothing.

## Gotchas

- `on_error` takes a `Proc`: `on_error: ->(ex : Exception) { ... }`; a block won't work. Its return value is ignored. If it raises, the process dies with the handler's exception.
- `Spawn::Group#wait` and `Spawn::Future#get` re-raise the original exception object (original backtrace). The process does not die.
- `Spawn::Group#wait` raises only after every fiber has finished. Later exceptions are dropped.
- In the macro form, argument expressions run in the caller: `spawn! f(Fiber.current.name), context: ctx` passes the caller's fiber name.
- `same_thread:` is not accepted (execution contexts reject it); passing it is a compile error.
- `context:` other than `nil` needs a runtime with execution contexts (Crystal 1.21+ default, not `-Dwithout_mt` / `-Dpreview_mt`).
- `exit: :immediate` can lose buffered output written by other fibers.
