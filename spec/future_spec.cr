require "./spec_helper"

describe Spawn::Future do
  it "returns the block's value" do
    Spawn.future { (1..100).sum }.get.should eq(5050)
  end

  it "infers the value type from the block" do
    future = Spawn.future { "value" }
    typeof(future).should eq(Spawn::Future(String))
    typeof(future.get).should eq(String)
  end

  it "returns nil from a nilable block" do
    Spawn.future { nil.as(Int32?) }.get.should be_nil
  end

  it "re-raises the block's exception on every #get" do
    future = Spawn.future { raise ArgumentError.new("Nope"); 1 }
    2.times { expect_raises(ArgumentError, "Nope") { future.get } }
  end

  it "reports completion with #done?" do
    gate = Channel(Nil).new
    future = Spawn.future { gate.receive; 1 }
    future.done?.should be_false
    gate.send(nil)
    future.get.should eq(1)
    future.done?.should be_true
  end

  it "names the fiber" do
    Spawn.future(name: "future") { Fiber.current.name }.get.should eq("future")
  end

  it "serves concurrent #get calls" do
    gate = Channel(Nil).new
    future = Spawn.future { gate.receive; 7 }
    results = Channel(Int32).new(3)
    3.times { spawn { results.send(future.get) } }
    gate.send(nil)
    Array.new(3) { results.receive }.should eq([7, 7, 7])
  end

  {% if Fiber.has_constant?(:ExecutionContext) %}
    it "spawns into the given execution context" do
      context = Fiber::ExecutionContext::Concurrent.new("spawn-bang-future")
      Spawn.future(context: context) { Fiber::ExecutionContext.current.name }.get.should eq("spawn-bang-future")
    end
  {% end %}
end
