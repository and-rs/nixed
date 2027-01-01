use git_diff.nu *
use git_index.nu *
use git_log.nu *

def _forgit_repo_root [] {
	let result = git rev-parse --show-toplevel | complete

	if $result.exit_code != 0 {
		error make {msg: "Not in a git repository"}
	}

	$result.stdout | str trim --right --char (char newline)
}

# Git starts shell aliases at the repository root.
cd ($env.PWD | path join ($env.GIT_PREFIX? | default ""))

$env.PATH = ($env.PATH | prepend ($env.FILE_PWD | path join helpers))

$env.FORGIT_NU_DEFAULT_FLAGS = [
	"--padding=1,0,0,1"
	"--ansi"
	"--cycle"
	"--multi"
	"--preview-window=right,60%"
	"--header-border=bottom"
	"--color=header:6"
	"--bind=ctrl-d:half-page-down,ctrl-u:half-page-up"
	"--bind=ctrl-alt-d:preview-page-down,ctrl-alt-u:preview-page-up"
]

def main [] { }

def "main b-prune" [] {
	let branches = (
    git branch --merged main --no-color --no-column
    | lines
    | where {|line| $line | str starts-with "  " }
    | each {|line| $line | str trim }
    | where {|branch| $branch != "main" }
  )

	if ($branches | is-empty) {
		print $"(ansi cyan)No branches to delete."

		return
	}

	print $"(ansi red)Branches to delete merged into main:\n"

	print $branches

	print

	let answer = (input $"(ansi cyan)prune branches? (ansi reset)[y]es / [n]o: ")

	if $answer in ["" "y" "yes"] {
		git branch -d -- ...$branches
	}
}

def "main ig" [] {
	let templates = (gh repo gitignore list)

	let selection = $templates | fzf --tmux | complete

	if $selection.exit_code in [1 130] { return }

	if $selection.exit_code != 0 {
		error make {
			msg: ($selection.stderr | str trim | default "fzf failed" -e)
		}
	}

	let template = $selection.stdout | str trim

	let result = gh repo gitignore view $template | complete

	if $result.exit_code != 0 {
		error make {
			msg: (
				$result.stderr
				| str trim
				| default "Could not fetch gitignore template" -e
			)
		}
	}

	$result.stdout | save -f .gitignore
}
