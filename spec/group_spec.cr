require "./spec_helper"

describe Spawn::Group do
  it "waits for every fiber" do
    results = Channel(Int32).new(10)
    Spawn::Group.wait do |group|
      10.times { |i| group.spawn { sleep 1.millisecond; results.send(i) } }
    end

    Array.new(10) { results.receive }.sort.should eq((0..9).to_a)
  end

  it "returns the spawned fiber with its name" do
    group = Spawn::Group.new
    group.spawn(name: "member") { }.name.should eq("member")
    group.wait
  end

  it "re-raises the first exception from #wait" do
    group = Spawn::Group.new
    group.spawn { raise ArgumentError.new("first") }
    group.spawn { sleep 50.milliseconds; raise "second" }

    expect_raises(ArgumentError, "first") { group.wait }
  end

  it "waits for the remaining fibers before raising" do
    finished = Atomic(Bool).new(false)
    expect_raises(Exception, "Nope") do
      Spawn::Group.wait do |group|
        group.spawn { raise "Nope" }
        group.spawn { sleep 50.milliseconds; finished.set(true) }
      end
    end
    finished.get.should be_true
  end

  it "keeps the process alive when a member raises" do
    group = Spawn::Group.new
    group.spawn { raise "Nope" }
    expect_raises(Exception, "Nope") { group.wait }
    expect_raises(Exception, "Nope") { group.wait }
  end

  {% if Fiber.has_constant?(:ExecutionContext) %}
    it "spawns into the given execution context" do
      context = Fiber::ExecutionContext::Concurrent.new("spawn-bang-group")
      names = Channel(String).new(1)
      Spawn::Group.wait do |group|
        group.spawn(context: context) { names.send(Fiber::ExecutionContext.current.name) }
      end
      names.receive.should eq("spawn-bang-group")
    end
  {% end %}
end
