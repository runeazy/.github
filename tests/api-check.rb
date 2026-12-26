# frozen_string_literal: true

# Runs api-check.yml's own script on small repositories: what must pass, and what must not.
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'yaml'

workflow = YAML.load_file(File.expand_path('../.github/workflows/api-check.yml', __dir__))
STEP = workflow.dig('jobs', 'breaking-changes', 'steps').last

def answer(fields)
  { 'type' => 'object', 'properties' => fields.to_h { |f| [f, { 'type' => 'string' }] }, 'required' => fields }
end

def operation(fields, more = {})
  json = { 'application/json' => { 'schema' => answer(fields) } }
  { 'responses' => { '200' => { 'description' => 'ok', 'content' => json } } }.merge(more)
end

def api(paths)
  JSON.generate('openapi' => '3.1.0', 'info' => { 'title' => 'T', 'version' => '1' }, 'paths' => paths)
end

BARE = { 'x-undescribed' => true, 'responses' => { '200' => { 'description' => 'ok' } } }.freeze
KEYED = operation(%w[id], 'parameters' => [
                    { 'name' => 'key', 'in' => 'header', 'required' => true, 'schema' => { 'type' => 'string' } }
                  ]).freeze
SPEC = 'app/openapi/app.internal.json'
BEFORE = { '/things' => { 'get' => operation(%w[id name]) }, '/more' => { 'post' => BARE } }.freeze
ACCEPTED = 'GET /things removed the required property `name` from the response with the `200` status'

def with(changes) = { SPEC => api(BEFORE.merge(changes)) }

CASES = {
  'nothing changed' => [true, with({})],
  'a field added' => [true, with('/things' => { 'get' => operation(%w[id name price]) })],
  'an operation described at last' => [true, with('/more' => { 'post' => KEYED })],
  'a field removed' => [false, with('/things' => { 'get' => operation(%w[id]) })],
  'an undescribed operation removed' => [false, with('/more' => {})],
  'the file removed' => [false, { SPEC => nil }],
  'a break accepted, with its reason' => [
    true,
    with('/things' => { 'get' => operation(%w[id]) }).merge('app/openapi/breaks.md' => "- #{ACCEPTED}: no app reads it.\n")
  ],
  'a break beside an accepted one' => [
    false,
    with('/things' => { 'get' => operation([]) }).merge('app/openapi/breaks.md' => "- #{ACCEPTED}: no app reads it.\n")
  ]
}.freeze

def commit(dir, files)
  files.each do |name, content|
    path = File.join(dir, name)
    next FileUtils.rm_f(path) if content.nil?

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end
  git = ['git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@example.com', '-c', 'commit.gpgsign=false']
  system(*git, 'add', '-A') && system(*git, 'commit', '-qm', 'x', '--allow-empty') || abort('git failed')
end

wrong = CASES.reject do |name, (passes, after)|
  Dir.mktmpdir do |dir|
    system('git', 'init', '-q', dir)
    commit(dir, SPEC => api(BEFORE))
    commit(dir, after)
    # As GitHub runs a step: the shell stops at the first command that fails.
    out, status = Open3.capture2e(STEP['env'], 'bash', '-e', '-o', 'pipefail', '-c', STEP['run'], chdir: dir)
    right = status.success? == passes
    puts "#{right ? 'ok   ' : 'WRONG'} #{name}"
    puts out unless right
    right
  end
end
abort("#{wrong.size} wrong") if wrong.any?
