# frozen_string_literal: true

server = File.expand_path("server#{Gem.win_platform? ? '.exe' : ''}", __dir__)

exit_code = IO.pipe do |ready_reader, ready_writer|
  pid = Process.spawn(server, out: ready_writer)
  begin
    ready_writer.close
    readiness = Thread.new { ready_reader.gets }
    unless readiness.join(10)
      abort 'Timed out waiting for the calculator Wire server to start'
    end
    unless readiness.value&.start_with?('Listening on ')
      abort 'Calculator Wire server exited before it was ready'
    end

    cucumber = Gem.bin_path('cucumber', 'cucumber')
    system(Gem.ruby, cucumber, *ARGV)
    status = $?
    status&.exitstatus || (status&.termsig ? 128 + status.termsig : 1)
  ensure
    begin
      Process.kill('KILL', pid)
    rescue Errno::ESRCH
      # Already exited; still reap it below.
    ensure
      Process.wait(pid)
      readiness&.join
    end
  end
end

exit exit_code
