# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require 'yaml'

def check(ok, description)
  abort "FAIL: #{description}" unless ok
end

flow = YAML.safe_load(File.read('.github/workflows/oss-ci.yml'))
check((flow['on'] || flow[true]).keys == ['workflow_call'], 'entry point must be reusable only')
check(flow['permissions'] == { 'contents' => 'read' }, 'read-only checkout')
check(!flow.to_s.match?(/secrets|github\.token|pull_request_target|id-token|upload-artifact/i), 'no privileged flows')
jobs = flow.fetch('jobs')
check(jobs.keys.sort == %w[plan result validate], 'review new jobs before adoption')
jobs.each_value do |job|
  check(job['runs-on'] == 'ubuntu-latest' && job['timeout-minutes'].between?(1, 25), 'bounded standard runners')
  check((job.keys & %w[permissions environment services container]).empty?, 'no privileged jobs')
  job['steps'].each do |step|
    if step['uses']
      check(step['uses'].match?(%r{\A(actions/checkout|actions/setup-node|pnpm/action-setup)@[0-9a-f]{40}\z}), 'action pin')
      if step['uses'].start_with?('actions/checkout')
        check(step.dig('with', 'persist-credentials') == false, 'checkout must discard credentials')
      end
    end
    check(!step['run'].to_s.include?('$' + '{{'), 'pass inputs via env')
  end
end

check(jobs['result']['if'] == 'always()' && jobs['result']['needs'].sort == %w[plan validate], 'gate dependencies')
check(jobs['validate'].dig('strategy', 'matrix', 'task').sort == %w[build test], 'both phases required')
paths = jobs['plan']['steps'].find { |step| step['id'] == 'paths' }.fetch('run')
gate = jobs['result']['steps'].first.fetch('run')
Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    git = lambda do |*args|
      out, err, status = Open3.capture3('git', '-c', 'user.name=Fixture', '-c', 'user.email=test@example.org',
                                       '-c', 'commit.gpgsign=false', *args)
      check(status.success?, err)
      out.strip
    end
    git.call('init', '-q')
    File.write('runtime.js', 'initial')
    git.call('add', '.')
    git.call('commit', '-qm', 'base')
    base = git.call('rev-parse', 'HEAD')
    classify = lambda do |expected, ref = base|
      output = File.join(dir, '.git', 'output')
      File.write(output, '')
      env = { 'GITHUB_OUTPUT' => output, 'BASE' => ref, 'DOCS' => "README.md\nROADMAP.md\nruntime.js" }
      _, err, status = Open3.capture3(env, 'bash', '-ec', paths)
      check(status.success? && File.read(output).strip == "mode=#{expected}", "scope #{expected} #{err}")
    end
    classify.call('full')
    File.write('README.md', 'docs')
    git.call('add', '.')
    git.call('commit', '-qm', 'docs')
    classify.call('docs')
    classify.call('full', '')
    docs = git.call('rev-parse', 'HEAD')
    git.call('mv', 'runtime.js', 'ROADMAP.md')
    git.call('commit', '-qm', 'rename')
    classify.call('full', docs)
    rename = git.call('rev-parse', 'HEAD')
    File.write('content.md', 'runtime lesson')
    git.call('add', '.')
    git.call('commit', '-qm', 'lesson')
    classify.call('full', rename)
    classify.call('full', base)
  end
end

%w[success failure cancelled skipped].product(%w[docs full unknown], %w[success failure cancelled skipped]).each do |plan, mode, result|
  env = { 'PLAN' => plan, 'MODE' => mode, 'VALIDATE' => result }
  _, _, status = Open3.capture3(env, 'bash', '-ec', gate)
  expected = plan == 'success' && [%w[docs skipped], %w[full success]].include?([mode, result])
  check(status.success? == expected, env.inspect)
end
puts 'PASS: OSS permissions, change classification and 48 gate combinations'
