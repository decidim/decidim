#!/usr/bin/env ruby
# frozen_string_literal: true

# Measure GitHub Actions wall-clock and job-minutes for a commit.
#
# Usage:
#   ruby ci_wall_clock.rb <full-commit-sha>
#   ruby ci_wall_clock.rb <sha> --event pull_request
#   ruby ci_wall_clock.rb <sha> --latest-per-workflow
#   ruby ci_wall_clock.rb <sha> --json
#
# Definitions:
#   job-minutes    Sum of every job's completed_at - started_at.
#   wall-clock     max(job end) - min(job start). Excludes queue before the first job.
#   commit-to-done min(run created) -> max(job end). Includes runner queue time.
#
# Requires: gh CLI, authenticated (`gh auth status`).

require "json"
require "open3"
require "optparse"
require "time"

DEFAULT_REPO = "decidim/decidim"

def gh_json(path)
  stdout, stderr, status = Open3.capture3("gh", "api", path, "--paginate", "--slurp")
  unless status.success?
    warn "gh api failed for #{path}:\n#{stderr}"
    exit 1
  end
  JSON.parse(stdout)
rescue Errno::ENOENT
  abort "gh CLI not found. Install it and run `gh auth login`."
end

def pages_items(pages, key)
  pages.flat_map { |page| page[key] || [] }
end

def fetch_runs(repo, sha, event)
  path = "repos/#{repo}/actions/runs?head_sha=#{sha}&per_page=100"
  runs = pages_items(gh_json(path), "workflow_runs")
  event ? runs.select { |run| run["event"] == event } : runs
end

def fetch_jobs(repo, run_id)
  path = "repos/#{repo}/actions/runs/#{run_id}/jobs?per_page=100"
  pages_items(gh_json(path), "jobs")
end

def parse_ts(value)
  value ? Time.iso8601(value) : nil
end

def workflow_name(name)
  name.start_with?("Code Quality:") ? name.split(":", 2).first : name
end

def minutes_between(from, to)
  (to - from) / 60.0
end

options = {
  repo: DEFAULT_REPO,
  event: nil,
  latest_per_workflow: false,
  json: false,
  include_skipped: false
}

OptionParser.new do |opts|
  opts.banner = "Usage: ci_wall_clock.rb <commit-sha> [options]"
  opts.on("--repo OWNER/REPO", "GitHub repository (default: #{DEFAULT_REPO})") { |v| options[:repo] = v }
  opts.on("--event EVENT", "Only include this event (push, pull_request, ...)") { |v| options[:event] = v }
  opts.on("--latest-per-workflow", "Count only the most recent run per workflow") { options[:latest_per_workflow] = true }
  opts.on("--json", "Emit JSON") { options[:json] = true }
  opts.on("--include-skipped", "Include skipped jobs") { options[:include_skipped] = true }
end.parse!

sha = ARGV.shift
abort "Usage: ci_wall_clock.rb <commit-sha> [options]" unless sha

all_runs = fetch_runs(options[:repo], sha, options[:event])
abort "No workflow runs found for #{sha}" if all_runs.empty?

incomplete = all_runs.reject { |run| run["status"] == "completed" }
warn "Warning: #{incomplete.size} run(s) are not completed; their jobs may be missing from the totals." unless incomplete.empty?

runs = all_runs
if options[:latest_per_workflow]
  latest = {}
  runs.each do |run|
    name = workflow_name(run["name"])
    key = [run["created_at"] || "", run["id"]]
    latest[name] = [key, run] if !latest[name] || (key <=> latest[name][0]).positive?
  end
  runs = latest.values.map(&:last)
end

rows = []
runs.sort_by { |run| run["created_at"] || "" }.each_with_index do |run, index|
  warn "  fetching jobs #{index + 1}/#{runs.size}: #{run['name']} (#{run['id']})"
  fetch_jobs(options[:repo], run["id"]).each do |job|
    next if job["conclusion"] == "skipped" && !options[:include_skipped]

    start_time = parse_ts(job["started_at"])
    end_time = parse_ts(job["completed_at"])
    next unless start_time && end_time

    rows << {
      run_id: run["id"],
      workflow: workflow_name(run["name"]),
      event: run["event"],
      run_created: parse_ts(run["created_at"]),
      job: job["name"],
      start: start_time,
      end: end_time,
      minutes: minutes_between(start_time, end_time),
      conclusion: job["conclusion"]
    }
  end
end

abort "No completed jobs found." if rows.empty?

starts = rows.map { |row| row[:start] }
ends = rows.map { |row| row[:end] }
run_creates = all_runs.filter_map { |run| parse_ts(run["created_at"]) }

wall = minutes_between(starts.min, ends.max)
commit_to_done = minutes_between(run_creates.min, ends.max)

workflows = rows.group_by { |row| row[:workflow] }.sort.to_h do |name, wf_rows|
  wf_starts = wf_rows.map { |row| row[:start] }
  wf_ends = wf_rows.map { |row| row[:end] }
  [
    name,
    {
      jobs: wf_rows.size,
      job_minutes: wf_rows.sum { |row| row[:minutes] }.round(1),
      wall_clock_minutes: minutes_between(wf_starts.min, wf_ends.max).round(1),
      first_job_start: wf_starts.min.iso8601,
      last_job_end: wf_ends.max.iso8601,
      conclusions: wf_rows.group_by { |row| row[:conclusion] }.transform_values(&:size)
    }
  ]
end

result = {
  commit: sha,
  runs: runs.size,
  jobs: rows.size,
  job_minutes: rows.sum { |row| row[:minutes] }.round(1),
  wall_clock_minutes: wall.round(1),
  commit_to_done_minutes: commit_to_done.round(1),
  first_job_start: starts.min.iso8601,
  last_job_end: ends.max.iso8601,
  conclusions: rows.group_by { |row| row[:conclusion] }.transform_values(&:size),
  workflows: workflows
}

if options[:json]
  puts JSON.pretty_generate(result)
  exit
end

puts
puts "Commit:          #{sha}"
puts "Runs / jobs:     #{result[:runs]} / #{result[:jobs]}"
puts format("Job-minutes:     %.1f", result[:job_minutes])
puts format("Wall-clock:      %.1f min  (%s -> %s)", result[:wall_clock_minutes], result[:first_job_start], result[:last_job_end])
puts format("Commit-to-done:  %.1f min  (includes queue)", result[:commit_to_done_minutes])
puts "Conclusions:     #{result[:conclusions]}"
puts
puts format("%-45s %4s %8s %9s %14s %14s", "Workflow", "Jobs", "Job-min", "Wall-min", "First start", "Last end")
result[:workflows].each do |name, wf|
  puts format(
    "%-45s %4d %8.1f %9.1f %14s %14s",
    name[0, 45],
    wf[:jobs],
    wf[:job_minutes],
    wf[:wall_clock_minutes],
    Time.iso8601(wf[:first_job_start]).strftime("%m-%d %H:%M"),
    Time.iso8601(wf[:last_job_end]).strftime("%m-%d %H:%M")
  )
end
