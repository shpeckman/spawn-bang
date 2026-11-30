require "spec"
require "../src/spawn-bang"

puts "Crystal #{Crystal::VERSION}"

if expected_version = ENV["ASDF_CRYSTAL_VERSION"]?
  raise "Expected Crystal #{expected_version}, got #{Crystal::VERSION}" unless Crystal::VERSION == expected_version
end

def crystal_eval_code(code : String, env : Process::Env = nil, args : Array(String) = [] of String) : Tuple(Process::Status, String, String)
  eval_stdin = IO::Memory.new(code)
  eval_stdout = IO::Memory.new
  eval_stderr = IO::Memory.new
  eval_status : Process::Status = Process.run(
    "crystal",
    ["eval", *args],
    env: env,
    input: eval_stdin,
    output: eval_stdout,
    error: eval_stderr
  )
  {eval_status, eval_stdout.to_s, eval_stderr.to_s}
end

# Whether the current compiler accepts *flag*, e.g. `-Dpreview_mt` was removed after Crystal 1.21.
def crystal_supports_flag?(flag : String) : Bool
  status, _output, _error = crystal_eval_code("nil", args: [flag])
  status.success?
end
