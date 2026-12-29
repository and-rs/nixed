def --env stop-git-watch [] {
	let id = $env.GIT_WATCH_JOB?

	if $id != null {
		try { job kill $id }

		hide-env GIT_WATCH_JOB
	}
}

# Insert one visual gap after commands, except commands that clear the screen.
$env.PROMPT_GAP = (($env.PROMPT_GAP? | default false | into string) == "true")

$env._GIT_WATCH_EXECUTED = false

hide-env --ignore-errors GIT_WATCH_JOB

$env.config.hooks.pre_execution = [
	{||
		stop-git-watch

		let line = commandline

		$env._GIT_WATCH_EXECUTED = ($line | str trim | is-not-empty)

		$env.PROMPT_GAP = not ($line =~ '^\s*(c|clear(\s+(-k|--keep-scrollback))?)\s*$')
	}
]

$env.config.hooks.pre_prompt = [
	{||
		stop-git-watch

		if $env.PROMPT_GAP {
			print ""

			$env.PROMPT_GAP = false
		}

		let executed = ($env._GIT_WATCH_EXECUTED? | default false | into string) == "true"

		$env._GIT_WATCH_EXECUTED = false

		if (
			$env.POSH_CONFIG? != null
			and (which watchexec | is-not-empty)
			and (which oh-my-posh | is-not-empty)
		) {
			let git_paths = (
				^git rev-parse --path-format=absolute --show-toplevel --git-dir --git-common-dir
				| complete
			)

			if $git_paths.exit_code == 0 {
				let parts = $git_paths.stdout | lines

				let repo_root = $parts.0

				let git_dir = $parts.1

				let common_refs = $parts.2 | path join "refs"

				let watch_args = (
					[
						"--postpone"
						"--quiet"
						"--debounce" "150ms"
						"--no-default-ignore"
						"--project-origin" $repo_root
						"-w" $repo_root
						"-W" $git_dir
					]
					++ (if ($common_refs | path exists) { ["-w" $common_refs] } else { [] })
					++ [
						"-i" "**/.git/objects/**"
						"-i" "**/.git/logs/**"
						"-i" "**/*.lock"
						"-i" "**/*.swp"
						"-i" "**/*~"
						"-i" "**/COMMIT_EDITMSG"
						"--shell=none"
						"--"
						"printf"
						"x\n"
					]
				)

				let status = $env.LAST_EXIT_CODE

				let execution_time = match $env.CMD_DURATION_MS {
					"0823" => -1
					$ms => ($ms | into int)
				}

				let no_status = not $executed

				let width = (term size).columns

				let shell_version = version | get version

				$env.GIT_WATCH_JOB = (job spawn --auto-kill {
					^watchexec ...$watch_args
					| lines
					| each {|_|
						(
							^oh-my-posh print primary
								--shell=nu
								$"--shell-version=($shell_version)"
								$"--status=($status)"
								$"--no-status=($no_status)"
								$"--execution-time=($execution_time)"
								$"--terminal-width=($width)"
						)
						| commandline set-prompt
					}
					| ignore
				})
			}
		}
	}
]

export-env {
	$env.TRANSIENT_PROMPT_INDICATOR_VI_INSERT = null

	$env.TRANSIENT_PROMPT_INDICATOR_VI_NORMAL = null

	$env.TRANSIENT_PROMPT_COMMAND = ""

	$env.TRANSIENT_PROMPT_INDICATOR = {|| $"(ansi grey)λ(ansi reset) " }

	$env.TRANSIENT_PROMPT_COMMAND_RIGHT = null

	$env.PROMPT_MULTILINE_INDICATOR = $"(ansi grey)▎ (ansi reset)"

	$env.TRANSIENT_PROMPT_MULTILINE_INDICATOR = $"(ansi grey)▎ (ansi reset)"
}
