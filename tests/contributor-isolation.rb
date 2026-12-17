# frozen_string_literal: true

require 'open3'
require 'securerandom'
require 'tmpdir'
require 'yaml'

def workflow(name)
  data = YAML.safe_load(File.read(".github/workflows/#{name}.yml"))
  data['on'] ||= data.delete(true) # YAML 1.1 interprets the key "on" as a boolean.
  data
end

def check(condition, message)
  abort "FAIL: #{message}" unless condition
end

# Check the actual PR entry points and their complete local call set. Treat a new
# action, runner or permission as a change to the trust boundary requiring review.
def read_only(name, flow)
  allowed = { 'contents' => 'read' }
  allowed['packages'] = 'read' if name == 'node'
  check(flow['permissions'] == allowed, "#{name}: expected #{allowed}")
  check(!flow.dig('on', 'workflow_call', 'secrets'), "#{name}: secret input")
  flow.fetch('jobs').each do |id, job|
    path = "#{name}/#{id}"
    check((job.keys & %w[permissions environment secrets container services]).empty?, "#{path}: privileged job")
    if job.key?('uses')
      check(%w[./.github/workflows/checks.yml ./.github/workflows/dco.yml].include?(job['uses']), "#{path}: unexpected workflow")
      next
    end
    check(job['runs-on'] == 'ubuntu-latest', "#{path}: unexpected runner")
    job.fetch('steps').each do |step|
      if step.key?('run')
        # Catch accidental publication or agent launches in the workflow itself.
        privileged = /\b(?:docker\s+(?:push|login)|npm\s+publish|gh\s+(?:api|release)|codex|claude)\b|--push\b/
        check(!step['run'].match?(privileged), "#{path}: privileged command")
        next
      end
      action, pin = step['uses'].split('@')
      check(%w[actions/checkout actions/setup-node actions/dependency-review-action].include?(action) &&
            pin&.match?(/\A[a-f0-9]{40}\z/), "#{path}: unexpected action or pin")
      check(step.dig('with', 'persist-credentials') == false, "#{path}: checkout credentials") if action == 'actions/checkout'
    end
  end
  credentials = /\$\{\{[^}]*(?:\bsecrets\b|\bgithub\s*(?:\[|\.token))/i
  check(!flow.to_s.match?(credentials), "#{name}: unexpected credentials")
end

events = { 'pull_request' => nil, 'push' => { 'branches' => ['main'] } }
main = "github.event_name == 'push' && github.ref == 'refs/heads/main'"
%w[ci contributor-isolation checks dco node].each do |name|
  flow = workflow(name)
  if %w[ci contributor-isolation].include?(name)
    check(flow['on'] == events, "#{name}: expected PR and main push only")
  else
    check(flow['on'].keys == ['workflow_call'], "#{name}: expected workflow_call only")
  end
  if name == 'contributor-isolation'
    jobs = flow.fetch('jobs')
    check(jobs.keys.sort == %w[policy trusted-build] && jobs['trusted-build']['if'] == main, 'trusted job must be main-only')
    %w[policy trusted-build].each do |id|
      command = 'ruby tests/contributor-isolation.rb'
      command += ' --build' if id == 'trusted-build'
      check(jobs[id]['steps'].map { |step| step['run'] }.compact == [command], "unexpected #{id} command")
    end
  elsif name == 'node'
    install = flow.dig('jobs', 'node', 'steps').find { |step| step['run'] == 'npm ci' }
    token = install.fetch('env').delete('NODE_AUTH_TOKEN')
    check(token == "${{ inputs.read-packages && github.event_name != 'pull_request_target' && " \
                   "(github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository) && " \
                   "secrets.GITHUB_TOKEN || '' }}", 'fork install must omit the registry token')
  end
  read_only(name, flow)
end

image = workflow('image')
job = image.fetch('jobs').fetch('image')
check(image['jobs'].keys == ['image'] && image['on'].keys == ['workflow_call'], 'unexpected image entry point')
check(job['if'] == "github.event_name != 'pull_request_target' && (github.event_name != 'pull_request' || " \
                   "(github.event.pull_request.head.repo.full_name == github.repository && !inputs.push))",
      'fork and privileged PR image calls must be rejected before runner selection')
check(image.dig('on', 'workflow_call', 'inputs', 'push', 'default') == false, 'publishing must be opt-in')
steps = job.fetch('steps')
['Sign in to GHCR', 'infra', 'Tell runeazy-infra'].each do |id|
  step = steps.find { |item| item['id'] == id || item['name'] == id }
  check(step && step['if'] == 'inputs.push', "#{id}: must require push")
end
build = steps.find { |step| step['id'] == 'build' }
check(build.dig('env', 'PUSH') == '${{ inputs.push }}', 'incorrect push input')
puts 'PASS: fork checks, checkout, package token and image publication guards'

# Exercise the real build shell with a synthetic context. Only a matching local
# command can be forwarded to Docker. No login, registry push or dispatch.
Dir.mktmpdir('ci-image-') do |dir|
  sha = SecureRandom.hex(20)
  tag = "ci-fixture:sha-#{sha}"
  File.write("#{dir}/Dockerfile", "FROM scratch\nCOPY sample /sample\n")
  File.write("#{dir}/sample", "fixture\n")
  env = {
    'PATH' => dir, 'RUNNER_TEMP' => dir, 'PUSH' => 'false', 'CONTEXT' => '.',
    'FILE' => '', 'BUILD_ARGS' => '', 'LICENCE' => '', 'NODE_AUTH_TOKEN' => '',
    'PROVENANCE' => 'false', 'GITHUB_REPOSITORY' => 'sample/disposable',
    'IMAGE' => 'ci-fixture', 'SHA' => sha
  }
  capture = %q{docker() { printf '%s\0' "$@"; }}
  output, status = Open3.capture2(env, '/bin/bash', '-c', capture + "\n" + build.fetch('run'),
                                 chdir: dir, unsetenv_others: true)
  args = output.split("\0")
  check(status.success? && args == [
    'buildx', 'build', '--load', '--platform', 'linux/amd64', '--provenance=false',
    '--label', 'org.opencontainers.image.source=https://github.com/sample/disposable',
    '--label', "org.opencontainers.image.revision=#{sha}", '--tag', tag, '.'
  ], 'dry run must produce one credential-free build with --load')
  puts 'PASS: image build command dry run'
  if ARGV == ['--build']
    check(system('docker', *args, chdir: dir), 'local build failed')
    begin
      check(system('docker', 'image', 'inspect', '--format', '{{.Id}}', tag), 'missing local image')
    ensure
      check(system('docker', 'image', 'rm', tag), 'fixture image cleanup failed')
    end
  end
end
