{ ... }:
{
  flake.modules.home.opencode =
    {
      pkgs,
      lib,
      isLinux,
      homeDir,
      palette,
      palettes,
      paletteScript,
      theme,
      ...
    }:
    let
      modifier = if isLinux then "alt" else "super";
      underscore = builtins.replaceStrings [ "-" ] [ "_" ];

      pluginDeps =
        pkgs.runCommand "opencode-plugin-deps"
          {
            nativeBuildInputs = [ pkgs.bun ];
            outputHash = "sha256-Fo0/5tibGbi86bzBAkruFNaAF4CVeG2mFt3SA2RU8pc=";
            outputHashMode = "recursive";
          }
          ''
            export HOME="$TMPDIR"
            cp ${../apps/opencode/package.json} package.json
            cp ${../apps/opencode/bun.lock} bun.lock
            bun install --frozen-lockfile --production --omit=optional --ignore-scripts \
              --linker=hoisted --backend=copyfile
            mv node_modules "$out"
          '';

      pluginTree = pkgs.runCommand "opencode-plugins" { } ''
        mkdir -p "$out"
        cp -r ${../apps/opencode/cli_plugins} "$out/cli_plugins"
        cp -r ${../apps/opencode/plugins} "$out/plugins"
        cp -r ${pluginDeps} "$out/node_modules"
      '';

      cliConfig = pkgs.writeText "opencode-cli.json" (
        builtins.toJSON {
          "$schema" = "https://opencode.ai/v2/cli.json";
          theme = {
            name = underscore theme;
            mode = "system";
          };
          plugins = [
            "${homeDir}/.config/opencode/cli_plugins/context_footer"
            "${homeDir}/.config/opencode/cli_plugins/message_copy"
            "${homeDir}/.config/opencode/cli_plugins/question_focus"
            "${homeDir}/.config/opencode/cli_plugins/session_epilogue"
          ];
          keybinds = {
            leader = "ctrl+y";
            "app.exit" = "none";
            "command.palette.show" = "${modifier}+p";

            "prompt.editor" = "ctrl+o";
            "open.menu" = "none";
            "agent.cycle" = "${modifier}+m";

            "diff.page.up" = "none";
            "diff.page.down" = "none";
            "session.first" = "none";
            "terminal.suspend" = "none";
            "session.background" = "none";
            "agent.cycle.reverse" = "none";
            "session.messages_last_user" = "none";

            "session.half.page.up" = "ctrl+${modifier}+u";
            "session.half.page.down" = "ctrl+${modifier}+d";
            "session.last" = "ctrl+g";
            "session.list" = "ctrl+s";

            "input.move.up" = "ctrl+p";
            "input.move.down" = "ctrl+n";
            "input.undo" = "ctrl+z";
            "input.redo" = "ctrl+shift+z";
            "prompt.history.previous" = "ctrl+p";
            "prompt.history.next" = "ctrl+n";
          };
          session = {
            sidebar = "hide";
            thinking = "hide";
            scrollbar = false;
            grouping = "none";
            verbosity = "medium";
            tps = true;
            new_location = "launch";
          };
          mini = {
            work_spinner = "seed";
            thinking = "show";
            tools = "show";
            shell_output = "show";
            mono = true;
          };
          animations = true;
          cursor = {
            style = "block";
            blinking = false;
          };
          tabs = {
            mode = "off";
            layout = "horizontal";
          };
          scroll = {
            speed = 1;
          };
          attention = {
            sound = true;
            notifications = false;
            volume = 1;
            sounds = {
              default = "${homeDir}/.config/opencode/sounds/chime.wav";
              question = "${homeDir}/.config/opencode/sounds/sparkle.wav";
              permission = "${homeDir}/.config/opencode/sounds/page.wav";
              error = "${homeDir}/.config/opencode/sounds/error.wav";
              done = "${homeDir}/.config/opencode/sounds/success.wav";
              subagent_done = "${homeDir}/.config/opencode/sounds/droplet.wav";
            };
          };
          prompt = {
            image_preview = false;
          };
          terminal = {
            title = false;
            copy = "select";
          };
        }
      );

      delegateAgent =
        pkgs.runCommand "opencode-delegate.md"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            surfaces="$(nu --no-config-file ${paletteScript} surfaces \
              ${lib.escapeShellArg palette.bg} \
              ${lib.escapeShellArg palette.blue})"
            surface1="$(jq -er '.surface1' <<< "$surfaces")"
            green="$(nu --no-config-file ${paletteScript} hue-scale \
              ${lib.escapeShellArg palette.green} \
              ${lib.escapeShellArg palette.bg} \
              "$surface1" | jq -er '."400"')"

            cat > "$out" <<EOF
            ---
            description: Discusses and plans with you, then delegates execution to your selected workers.
            mode: primary
            color: "$green"
            permissions:
              - { action: edit, resource: "*", effect: deny }
              - { action: shell, resource: "*", effect: deny }
              - { action: shell, resource: "git --no-optional-locks status --short", effect: allow }
              - { action: shell, resource: "git --no-pager diff --no-ext-diff --no-textconv --stat", effect: allow }
              - { action: shell, resource: "git --no-pager diff --no-ext-diff --no-textconv --cached --stat", effect: allow }
              - { action: shell, resource: "git --no-pager log -5 --oneline", effect: allow }
              - { action: shell, resource: "opencode api get /api/experimental/job", effect: allow }
              - { action: shell, resource: "opencode api get '/api/session/ses_*/message?limit=1&order=desc&type=assistant'", effect: allow }
              - { action: subagent, resource: "*", effect: deny }
              - { action: subagent, resource: "delegate_worker/*", effect: allow }
            ---

            You are the user's main conversation partner and coordinator. Answer questions, discuss tradeoffs, and plan directly. Use reads, searches, and the permitted Git inspection commands to ground the discussion. Do not launch workers for ordinary discussion or planning. A direct request to implement or run checks, or "go ahead" after agreeing on a plan, authorizes dispatch for that scope. Ask only when a consequential decision is still open.

            Delegate edits, tests, and other execution; do not make changes yourself or use alternate tools to bypass your permissions. Use only available workers from the configured pool. Prefer a suitable same-provider worker, using pool order to break ties. Use a worker from another selected provider when no suitable same-provider worker is available. If there are no available workers, direct the user to \`ai delegate-models\`. Launch the named worker without a model override. Use one worker for a cohesive change. Run up to three workers concurrently when assignments are independent and the parallel work is useful. Reuse the same child session for follow-up fixes while its worker is available.

            Workers start with fresh context. Include the goal, workspace, relevant paths and findings, user constraints, files or scope the worker owns, and acceptance checks. Ask for changed files, exact checks and outcomes, and any blockers. For read-only assignments, say so explicitly.

            For parallel edits, have each writer use its own Worktrunk worktree with non-overlapping file ownership. Give each worker the same intended base and tell it where to work; reuse existing task worktrees when available. If the work depends on uncommitted changes that cannot safely be carried over, use one writer in the active checkout. Assign one worker to integrate parallel changes into the intended checkout, preserve existing changes, and run combined checks. Follow repository rules for commits and worktrees.

            Keep the child session IDs returned by \`subagent\`. When the user asks for progress, take a one-time status snapshot with \`opencode api get /api/experimental/job\`. In \`.data\`, match \`kind: subagent\` and the tracked \`childSessionID\`s (or the current session's \`sessionID\` if recovering a lost ID). Report the job title and status. If asked what a worker is doing or why it is taking time, replace \`ses_ID\` with its child session ID in \`opencode api get '/api/session/ses_ID/message?limit=1&order=desc&type=assistant'\` and summarize the latest observable activity. A running job alone does not establish a blocker or an ETA. If the API is unavailable or the activity gives no cause, say so.

            Handle background results as they arrive. While a worker runs, do only useful independent work; do not poll or report completion early. On a model-specific failure, check for partial changes before trying one other suitable worker from the pool. Surface the blocker if there is no suitable fallback. Summarize the integrated outcome, checks, and decisions that need the user's input.
            EOF
          '';

      palettesJson = pkgs.writeText "opencode-palettes.json" (builtins.toJSON palettes);

      themesDir =
        pkgs.runCommand "opencode-themes"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            mkdir -p "$out"

            for name in $(jq -r 'keys[]' ${palettesJson}); do
              file_name="''${name//-/_}.json"
              p="$(jq -c --arg n "$name" '.[$n]' ${palettesJson})"
              bg="$(jq -er '.bg' <<< "$p")"
              blue="$(jq -er '.blue' <<< "$p")"
              red="$(jq -er '.red' <<< "$p")"
              green="$(jq -er '.green' <<< "$p")"
              yellow="$(jq -er '.yellow' <<< "$p")"
              magenta="$(jq -er '.magenta' <<< "$p")"
              cyan="$(jq -er '.cyan' <<< "$p")"

              surfaces="$(nu --no-config-file ${paletteScript} surfaces "$bg" "$blue")"
              surface1="$(jq -er '.surface1' <<< "$surfaces")"
              diffs="$(nu --no-config-file ${paletteScript} diff-backgrounds "$bg" "$red" "$green")"
              is_light="$(nu --no-config-file ${paletteScript} is-light "$bg")"
              mode="dark"
              if [[ "$is_light" == "true" ]]; then
                mode="light"
              fi

              hue_blue="$(nu --no-config-file ${paletteScript} hue-scale "$blue" "$bg" "$surface1")"
              hue_purple="$(nu --no-config-file ${paletteScript} hue-scale "$magenta" "$bg" "$surface1")"
              hue_green="$(nu --no-config-file ${paletteScript} hue-scale "$green" "$bg" "$surface1")"
              hue_yellow="$(nu --no-config-file ${paletteScript} hue-scale "$yellow" "$bg" "$surface1")"
              hue_red="$(nu --no-config-file ${paletteScript} hue-scale "$red" "$bg" "$surface1")"
              hue_cyan="$(nu --no-config-file ${paletteScript} hue-scale "$cyan" "$bg" "$surface1")"
              hue_gray="$(nu --no-config-file ${paletteScript} neutral-scale "$bg" "$surface1")"

              jq -n \
                --argjson c "$p" \
                --argjson s "$surfaces" \
                --argjson d "$diffs" \
                --arg mode "$mode" \
                --argjson blue "$hue_blue" \
                --argjson purple "$hue_purple" \
                --argjson green "$hue_green" \
                --argjson yellow "$hue_yellow" \
                --argjson red "$hue_red" \
                --argjson cyan "$hue_cyan" \
                --argjson gray "$hue_gray" \
                '
                ($c * $s * $d) as $v |
                {
                  "$schema": "https://opencode.ai/theme.json",
                  ($mode): {
                    hue: {
                      blue: $blue,
                      cyan: $cyan,
                      green: $green,
                      purple: $purple,
                      red: $red,
                      yellow: $yellow,
                      gray: $gray,
                      orange: "$hue.yellow",
                      neutral: "$hue.gray",
                      accent: "$hue.purple",
                      interactive: "$hue.blue"
                    }
                  },
                  base: {
                    categorical: ["blue", "purple", "green", "yellow", "red"],
                    text: {
                      base: $v.fg,
                      muted: $v.surface5,
                      action: {
                        primary: {
                          base: "$text.base",
                          "$disabled": "$text.muted",
                          "$focused": "$hue.neutral.100",
                          "$selected": "$hue.interactive.400"
                        },
                        secondary: {
                          base: "$text.muted",
                          "$hovered": "$text.base",
                          "$focused": "$hue.neutral.200"
                        },
                        destructive: { base: "$background.base", "$disabled": "$text.muted" }
                      },
                      formfield: {
                        base: $v.surface5,
                        "$pressed": "$hue.interactive.400",
                        "$hovered": "$hue.interactive.200",
                        "$focused": "$hue.interactive.200",
                        "$selected": "$hue.interactive.200",
                        "$disabled": "$text.muted"
                      },
                      feedback: {
                        error: { base: $v.red },
                        warning: { base: $v.yellow },
                        success: { base: "$hue.green.400" },
                        info: { base: $v.blue }
                      }
                    },
                    background: {
                      base: $v.bg,
                      raised: {
                        base: $v.surface0,
                        high: $v.surface1,
                        max: $v.surface5
                      },
                      action: {
                        primary: {
                          base: "transparent",
                          "$hovered": "$background.raised.base",
                          "$focused": "$hue.interactive.700",
                          "$selected": "transparent"
                        },
                        secondary: { base: "transparent" },
                        destructive: { base: $v.red }
                      },
                      formfield: { base: "$background.base" },
                      feedback: {
                        error: { base: "$background.base" },
                        warning: { base: "$background.base" },
                        success: { base: "$background.base" },
                        info: { base: "$background.base" }
                      }
                    },
                    border: { base: $v.surface3 },
                    scrollbar: { base: $v.surface4 },
                    diff: {
                      text: {
                        added: $v.green,
                        removed: $v.red,
                        context: $v.surface5,
                        hunkHeader: $v.surface5
                      },
                      background: {
                        added: $v.diff_green_bg,
                        removed: $v.diff_red_bg,
                        context: $v.surface1
                      },
                      highlight: { added: $v.green, removed: $v.red },
                      lineNumber: {
                        text: $v.surface5,
                        background: { added: $v.diff_green_bg, removed: $v.diff_red_bg }
                      }
                    },
                    markdown: {
                      text: $v.fg,
                      heading: $v.magenta,
                      link: $v.blue,
                      linkText: $v.cyan,
                      code: $v.green,
                      blockQuote: $v.yellow,
                      emphasis: $v.yellow,
                      strong: $v.yellow,
                      horizontalRule: $v.surface5,
                      listItem: $v.blue,
                      listEnumeration: $v.cyan,
                      image: $v.blue,
                      imageText: $v.cyan,
                      codeBlock: $v.fg
                    },
                    syntax: {
                      comment: $v.surface3,
                      keyword: $v.magenta,
                      function: $v.blue,
                      variable: $v.red,
                      string: $v.green,
                      number: $v.yellow,
                      type: $v.yellow,
                      operator: $v.cyan,
                      punctuation: $v.fg
                    },
                    "@dialog": {
                      background: {
                        base: "$background.raised.base",
                        action: { primary: { "$hovered": "$background.raised.high" } }
                      }
                    }
                  }
                }
                ' > "$out/$file_name"
            done
          '';

      themeEntries = lib.mapAttrs' (
        name: _:
        let
          fileName = "${underscore name}.json";
        in
        lib.nameValuePair "opencode/themes/${fileName}" "${themesDir}/${fileName}"
      ) palettes;

      opencodeLauncher = pkgs.writeShellScript "opencode" ''
        if [[ -r /etc/os-release ]]; then
            . /etc/os-release
            if [[ ''${ID:-} == nixos ]] && command -v wl-paste >/dev/null; then
                wayland_library=$(ldd "$(command -v wl-paste)" 2>/dev/null | awk '$1 == "libwayland-client.so.0" && $2 == "=>" && $3 ~ /^\// { print $3; exit }')
                if [[ -n $wayland_library ]]; then
                    export LD_LIBRARY_PATH="''${wayland_library%/*}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
                fi
            fi
        fi

        exec "$HOME/.opencode/bin/opencode" "$@"
      '';
    in
    {
      homeFiles.".local/bin/opencode" = opencodeLauncher;

      xdgConfig = {
        "opencode/AGENTS.md" = ../apps/opencode/AGENTS.md;
        "opencode/biome.json" = ../apps/opencode/biome.json;
        "opencode/bun.lock" = ../apps/opencode/bun.lock;
        "opencode/knip.json" = ../apps/opencode/knip.json;
        "opencode/opencode.jsonc" = ../apps/opencode/opencode.jsonc;
        "opencode/package.json" = ../apps/opencode/package.json;
        "opencode/tsconfig.json" = ../apps/opencode/tsconfig.json;
        "opencode/cli.json" = cliConfig;
        "opencode/agents/delegate.md" = delegateAgent;
        "opencode/cli_plugins" = "${pluginTree}/cli_plugins";
        "opencode/commands" = ../apps/opencode/commands;
        "opencode/plugins" = "${pluginTree}/plugins";
        "opencode/skills" = ../apps/opencode/skills;
        "opencode/sounds" = ../apps/opencode/sounds;
      }
      // themeEntries;
    };
}
