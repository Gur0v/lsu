source = File.read(File.expand_path('../bin/steam', __dir__))
condition = source.lines.find { |line| line.start_with?('if processes.any?') }.delete_prefix('if ')
processes = [{'pid' => Process.pid, 'state' => 'S', 'command' => '/usr/local/bin/steam'}]
raise 'launcher detected itself as Steam' if eval(condition, binding)
processes << {'pid' => Process.pid + 1, 'state' => 'S', 'command' => '/home/steam/.steam/steam/ubuntu12_32/steam'}
raise 'running Steam was not detected' unless eval(condition, binding)
processes.last['state'] = 'Z'
raise 'zombie detected as running Steam' if eval(condition, binding)
puts 'Steam process detection tests passed'
