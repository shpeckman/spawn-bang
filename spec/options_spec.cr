require "./spec_helper"

private def send_context_name(channel : Channel(String)) : Nil
  {% if Fiber.has_constant?(:ExecutionContext) %}
    channel.send(Fiber::ExecutionContext.current.name)
  {% end %}
end

private def run_work(channel : Channel(String), value : Int32, tag : String) : Nil
  channel.send "#{value} #{tag} #{Fiber.current.name}"
end

describe "spawn! options" do
  it "returns the spawned fiber" do
    done = Channel(Nil).new
    fiber = spawn!(name: "returned") { done.send(nil) }
    fiber.name.should eq("returned")
    done.receive
  end

  it "names the fiber in the macro call form" do
    channel = Channel(String).new
    spawn!(run_work(channel, 1, tag: "x"), name: "macro")
    channel.receive.should eq("1 x macro")
  end

  it "passes the exception to on_error" do
    errors = Channel(Exception).new(1)
    spawn!(on_error: ->(ex : Exception) { errors.send(ex) }) { raise ArgumentError.new("Nope") }

    ex = errors.receive
    ex.should be_a(ArgumentError)
    ex.message.should eq("Nope")
  end

  it "accepts an on_error handler that returns a value" do
    errors = Channel(String).new(1)
    spawn!(on_error: ->(ex : Exception) { errors.send(ex.message.to_s); 42 }) { raise "Nope" }
    errors.receive.should eq("Nope")
  end

  it "passes on_error through the macro call form" do
    errors = Channel(Exception).new(1)
    spawn!(raise(ArgumentError.new("Nope")), on_error: ->(ex : Exception) { errors.send(ex) })
    errors.receive.message.should eq("Nope")
  end

  {% if Fiber.has_constant?(:ExecutionContext) %}
    describe "context:" do
      it "spawns the block into the given execution context" do
        context = Fiber::ExecutionContext::Concurrent.new("spawn-bang-block")
        channel = Channel(String).new
        spawn!(context: context) { channel.send(Fiber::ExecutionContext.current.name) }
        channel.receive.should eq("spawn-bang-block")
      end

      it "spawns the macro call into the given execution context" do
        context = Fiber::ExecutionContext::Concurrent.new("spawn-bang-call")
        channel = Channel(String).new
        spawn!(send_context_name(channel), context: context)
        channel.receive.should eq("spawn-bang-call")
      end
    end
  {% end %}
end
