require "wait_group"

# Fiber helpers that refuse to let exceptions vanish: `spawn!` kills the process,
# `Spawn::Group` and `Spawn::Future` re-raise in the waiting fiber.
module Spawn
  {% if Fiber.has_constant?(:ExecutionContext) %}
    # Type accepted by the *context* parameters: `Fiber::ExecutionContext`,
    # or `Nil` when the runtime has no execution contexts (`-Dwithout_mt`, `-Dpreview_mt`).
    alias Context = Fiber::ExecutionContext
  {% else %}
    # Type accepted by the *context* parameters: `Fiber::ExecutionContext`,
    # or `Nil` when the runtime has no execution contexts (`-Dwithout_mt`, `-Dpreview_mt`).
    alias Context = Nil
  {% end %}

  # How `spawn!` terminates the process after an unhandled exception.
  enum Exit
    # Exits with status 1 through `::exit`, running `at_exit` handlers.
    Graceful
    # Exits with status 1 at once, skipping `at_exit` handlers and unflushed IO buffers.
    Immediate
  end

  # Spawns a fiber running *block* and returns a `Future` for its result.
  #
  # An exception raised by *block* is re-raised by `Future#get`.
  #
  # ```
  # sum = Spawn.future { (1..100).sum }
  # sum.get # => 5050
  # ```
  def self.future(*, name : String? = nil, context : Context? = nil, &block : -> T) : Future(T) forall T
    Future(T).new(name, context, &block)
  end

  # :nodoc:
  # Spawns into *context*, or into the current context like `::spawn` when nil.
  def self.fiber(name : String?, context : Context?, &block : ->) : Fiber
    if context
      context.spawn(name: name, &block)
    else
      ::spawn(name: name, &block)
    end
  end

  # :nodoc:
  # Reports *ex* on STDERR and terminates the process. Errors while reporting
  # (e.g. a closed STDERR) must not prevent termination.
  def self.die(ex : Exception, mode : Exit) : NoReturn
    begin
      STDERR.print "Unhandled exception in spawn!: "
      ex.inspect_with_backtrace(STDERR)
      STDERR.print "spawn!: Fatal. Dying...\n"
      STDERR.flush
    rescue
    end

    if mode.immediate?
      LibC._exit(1)
    else
      ::exit(1)
    end
  end

  # Runs fibers and waits for all of them, re-raising the first exception any of them raised.
  #
  # ```
  # Spawn::Group.wait do |group|
  #   urls.each { |url| group.spawn { fetch(url) } }
  # end
  # ```
  class Group
    # Yields a new group, then waits for every fiber spawned in it.
    #
    # Raises the first exception raised by any of those fibers.
    def self.wait(& : Group ->) : Nil
      group = new
      yield group
      group.wait
    end

    def initialize
      @wait_group = WaitGroup.new
      @error = Atomic(Exception?).new(nil)
    end

    # Spawns a fiber running *block* as part of the group and returns it.
    #
    # The fiber spawns into *context*, or into the current execution context when nil.
    def spawn(*, name : String? = nil, context : Context? = nil, &block) : Fiber
      @wait_group.add
      Spawn.fiber(name, context) do
        block.call
      rescue ex
        @error.compare_and_set(nil, ex)
      ensure
        @wait_group.done
      end
    end

    # Blocks until every fiber spawned in the group has finished.
    #
    # Raises the first exception raised by any of those fibers.
    def wait : Nil
      @wait_group.wait
      if ex = @error.get
        raise ex
      end
    end
  end

  # The eventual result of a block running in its own fiber; see `Spawn.future`.
  class Future(T)
    @value : T?
    @error : Exception?

    # :nodoc:
    def initialize(name : String?, context : Context?, &block : -> T)
      @done = Channel(Nil).new
      Spawn.fiber(name, context) do
        @value = block.call
      rescue ex
        @error = ex
      ensure
        @done.close
      end
    end

    # Returns the block's value, blocking until the fiber has finished.
    #
    # Raises the exception the block raised, on every call.
    def get : T
      @done.receive?
      if ex = @error
        raise ex
      end
      @value.as(T)
    end

    # Returns `true` once the fiber has finished, whether it returned or raised.
    def done? : Bool
      @done.closed?
    end
  end
end

# Spawns a fiber running *block* and terminates the process if *block* raises.
#
# The fiber spawns into *context*, or into the current execution context when nil.
# When *on_error* is given it receives the exception instead, and the process
# survives unless *on_error* raises in turn. *exit* selects how the process
# terminates; see `Spawn::Exit`.
#
# ```
# errors = Channel(Exception).new(1)
# spawn!(name: "worker") { work }
# spawn!(exit: :immediate) { work }
# spawn!(on_error: ->(ex : Exception) { errors.send(ex) }) { work }
# ```
def spawn!(*, name : String? = nil, context : Spawn::Context? = nil, exit : Spawn::Exit = :graceful, on_error : (Exception ->)? = nil, &block) : Fiber
  Spawn.fiber(name, context) do
    block.call
  rescue ex
    if handler = on_error
      begin
        handler.call(ex)
      rescue handler_ex
        Spawn.die(handler_ex, exit)
      end
    else
      Spawn.die(ex, exit)
    end
  end
end

# Spawns a fiber running *call* like `spawn!` with a block, evaluating the
# arguments of *call* immediately instead of when the fiber runs.
#
# ```
# i = 0
# while i < 5
#   spawn! print(i)
#   i += 1
# end
# # Output: 01234
# ```
macro spawn!(call, *, name = nil, context = nil, exit = :graceful, on_error = nil, &block)
  {% if block %}
    {% raise "`spawn!(call)` can't be invoked with a block, did you mean `spawn!(name: ...) { ... }`?" %}
  {% end %}

  {% if call.is_a?(Call) %}
    ->(
      {% for arg, i in call.args %}
        __arg{{i}} : typeof({{arg.is_a?(Splat) ? arg.exp : arg}}),
      {% end %}
      {% if call.named_args %}
        {% for narg, i in call.named_args %}
          __narg{{i}} : typeof({{narg.value}}),
        {% end %}
      {% end %}
      ) {
      spawn!(name: {{name}}, context: {{context}}, exit: {{exit}}, on_error: {{on_error}}) do
        {% if call.receiver %}{{ call.receiver }}.{% end %}{{call.name}}(
          {% for arg, i in call.args %}
            {% if arg.is_a?(Splat) %}*{% end %}__arg{{i}},
          {% end %}
          {% if call.named_args %}
            {% for narg, i in call.named_args %}
              {{narg.name}}: __narg{{i}},
            {% end %}
          {% end %}
        )
      end
      }.call(
        {% for arg in call.args %}
          {{arg.is_a?(Splat) ? arg.exp : arg}},
        {% end %}
        {% if call.named_args %}
          {{call.named_args.map(&.value).splat}}
        {% end %}
      )
  {% else %}
    spawn!(name: {{name}}, context: {{context}}, exit: {{exit}}, on_error: {{on_error}}) do
      {{call}}
    end
  {% end %}
end
