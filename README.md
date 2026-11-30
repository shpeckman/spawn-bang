# spawn-bang

Fork of [compumike/spawn-bang](https://github.com/compumike/spawn-bang) by Michael F. Robbins.

In [Crystal](https://crystal-lang.org/), an unhandled exception in the main `Fiber` causes the process to die with `exit(1)`, while an unhandled exception in a `spawn`-ed Fiber will print the exception to STDERR and stop that Fiber, but the process will otherwise keep running. This makes it far too easy to have an unnoticed, unhandled exception. This **spawn-bang** shard makes available a top-level method and macro `spawn!` which is identical to `spawn` but will terminate the process with `exit(1)` if there is an unhandled exception.

In general, you can always replace `spawn` with `spawn!`. You are still free to (and encouraged to) implement your own exception handling within `spawn!`, especially for exceptions you know are likely to happen and you'd like to ignore or handle without killing the process. Using `spawn!` simply changes the default behavior for unhandled exceptions.

## How it works

The code:

```crystal
require "spawn-bang"

spawn! do
  # YOUR CODE GOES HERE
end
```

is equivalent to:

```crystal
spawn do
  begin
    # YOUR CODE GOES HERE
  rescue ex
    begin
      STDERR.print "Unhandled exception in spawn!: "
      ex.inspect_with_backtrace(STDERR)
      STDERR.print "spawn!: Fatal. Dying...\n"
      STDERR.flush
    ensure
      exit(1)
    end
  end
end
```

A macro version is also provided for compatibility with the macro version of `spawn`: `spawn! work(a, b)` evaluates the arguments immediately. See [Spawning a call](https://crystal-lang.org/reference/guides/concurrency.html#spawning-a-call).

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     spawn-bang:
       github: shpeckman/spawn-bang
   ```

2. Run `shards install`

## Usage

1. Add `require "spawn-bang"`

2. Replace all occurences of `spawn` with `spawn!`

### `spawn!` options

All options work with both the block form and the macro call form (`spawn! work(a), name: "w"`). `spawn!` returns the spawned `Fiber`.

| Option | Default | Effect |
|---|---|---|
| `name : String?` | `nil` | Fiber name, as with `spawn`. |
| `context : Spawn::Context?` | `nil` | Execution context to spawn into; `nil` spawns into the current one, like `spawn`. |
| `exit : Spawn::Exit` | `:graceful` | `:graceful` exits through `exit(1)` and runs `at_exit` handlers; `:immediate` exits with status 1 at once, skipping `at_exit` handlers. |
| `on_error : (Exception ->)?` | `nil` | Receives the exception instead of terminating the process. If the handler raises, the process terminates. |

```crystal
errors = Channel(Exception).new(16)

spawn!(name: "worker") { work }
spawn!(context: Fiber::ExecutionContext::Parallel.new("workers", 4)) { work }
spawn!(exit: :immediate) { work }
spawn!(on_error: ->(ex : Exception) { errors.send(ex) }) { work }
spawn! work(item), name: "worker", exit: :immediate
```

`Spawn::Context` is `Fiber::ExecutionContext`, or `Nil` when the runtime has no execution contexts (`-Dwithout_mt`, or `-Dpreview_mt` on Crystal 1.21), where only `context: nil` is accepted.

### `Spawn::Group`

Runs fibers and waits for all of them. `#wait` re-raises the first exception any of them raised, in the waiting fiber, after every fiber has finished. The process keeps running.

```crystal
Spawn::Group.wait do |group|
  urls.each { |url| group.spawn { fetch(url) } }
end

group = Spawn::Group.new
group.spawn(name: "a", context: ctx) { work }
group.wait
```

### `Spawn.future`

Runs a block in its own fiber and returns a `Spawn::Future(T)`, where `T` is the block's type. `#get` blocks until the fiber has finished, then returns the value or re-raises the block's exception, on every call. `#done?` returns whether the fiber has finished.

```crystal
sum = Spawn.future(name: "sum") { (1..100).sum }
sum.done? # => false (probably)
sum.get   # => 5050
```

### Compatibility

Tested with Crystal 1.20 and 1.21 (including `-Dpreview_mt`), and 1.23 with execution contexts and `-Dwithout_mt`. The `same_thread` argument of `spawn` is not supported: execution contexts reject it.

## See also

- [crystal/src/concurrent.cr](https://github.com/crystal-lang/crystal/blob/master/src/concurrent.cr)
- [Crystal Concurrency Guide](https://crystal-lang.org/reference/guides/concurrency.html)
- [Proposal for spawn! on Crystal forum](https://forum.crystal-lang.org/t/proposal-add-spawn-to-exit-1-on-any-unhandled-exception-in-spawned-fiber/7432)
