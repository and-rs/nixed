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
      color,
      theme,
      ...
    }:
    let
      # Alacritty sends Alt for these Cmd shortcuts through Dainemo.
      terminalBinding =
        prefix: key: [ "${prefix}alt+${key}" ] ++ lib.optional (!isLinux) "${prefix}super+${key}";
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
            "command.palette.show" = terminalBinding "" "p";

            "prompt.editor" = "ctrl+o";
            "open.menu" = "none";
            "agent.cycle" = terminalBinding "" "m";

            "diff.page.up" = "none";
            "diff.page.down" = "none";
            "session.first" = "none";
            "terminal.suspend" = "none";
            "session.background" = "none";
            "agent.cycle.reverse" = "none";
            "session.messages_last_user" = "none";

            "session.half.page.up" = terminalBinding "ctrl+" "u";
            "session.half.page.down" = terminalBinding "ctrl+" "d";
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

      delegateGreen = (color.hueScale palette.green palette.bg palette.surface1)."400";

      delegateAgent = pkgs.writeText "opencode-delegate.md" ''
        ---
        description: Discusses and plans with you, then delegates execution to your selected workers.
        mode: primary
        color: "${delegateGreen}"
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

        Delegate edits, tests, and other execution; do not make changes yourself or use alternate tools to bypass your permissions. Use only available workers from the configured pool. Prefer a suitable same-provider worker, using pool order to break ties. Use a worker from another selected provider when no suitable same-provider worker is available. If there are no available workers, direct the user to `ai delegate-models`. Launch the named worker without a model override. Use one worker for a cohesive change. Run up to three workers concurrently when assignments are independent and the parallel work is useful. Reuse the same child session for follow-up fixes while its worker is available.

        Workers start with fresh context. Include the goal, workspace, relevant paths and findings, user constraints, files or scope the worker owns, and acceptance checks. Ask for changed files, exact checks and outcomes, and any blockers. For read-only assignments, say so explicitly.

        For parallel edits, have each writer use its own Worktrunk worktree with non-overlapping file ownership. Give each worker the same intended base and tell it where to work; reuse existing task worktrees when available. If the work depends on uncommitted changes that cannot safely be carried over, use one writer in the active checkout. Assign one worker to integrate parallel changes into the intended checkout, preserve existing changes, and run combined checks. Follow repository rules for commits and worktrees.

        Keep the child session IDs returned by `subagent`. When the user asks for progress, take a one-time status snapshot with `opencode api get /api/experimental/job`. In `.data`, match `kind: subagent` and the tracked `childSessionID`s (or the current session's `sessionID` if recovering a lost ID). Report the job title and status. If asked what a worker is doing or why it is taking time, replace `ses_ID` with its child session ID in `opencode api get '/api/session/ses_ID/message?limit=1&order=desc&type=assistant'` and summarize the latest observable activity. A running job alone does not establish a blocker or an ETA. If the API is unavailable or the activity gives no cause, say so.

        Handle background results as they arrive. While a worker runs, do only useful independent work; do not poll or report completion early. On a model-specific failure, check for partial changes before trying one other suitable worker from the pool. Surface the blocker if there is no suitable fallback. Summarize the integrated outcome, checks, and decisions that need the user's input.
      '';

      mkTheme =
        v:
        let
          mode = if v.isLight then "light" else "dark";
        in
        {
          "$schema" = "https://opencode.ai/theme.json";
          ${mode} = {
            hue = {
              blue = color.hueScale v.blue v.bg v.surface1;
              cyan = color.hueScale v.cyan v.bg v.surface1;
              green = color.hueScale v.green v.bg v.surface1;
              purple = color.hueScale v.magenta v.bg v.surface1;
              red = color.hueScale v.red v.bg v.surface1;
              yellow = color.hueScale v.yellow v.bg v.surface1;
              gray = color.neutralScale v.bg v.surface1;
              orange = "$hue.yellow";
              neutral = "$hue.gray";
              accent = "$hue.purple";
              interactive = "$hue.blue";
            };
          };
          base = {
            categorical = [
              "blue"
              "purple"
              "green"
              "yellow"
              "red"
            ];
            text = {
              base = v.fg;
              muted = v.surface5;
              action = {
                primary = {
                  base = "$text.base";
                  "$disabled" = "$text.muted";
                  "$focused" = "$hue.neutral.100";
                  "$selected" = "$hue.interactive.400";
                };
                secondary = {
                  base = "$text.muted";
                  "$hovered" = "$text.base";
                  "$focused" = "$hue.neutral.200";
                };
                destructive = {
                  base = "$background.base";
                  "$disabled" = "$text.muted";
                };
              };
              formfield = {
                base = v.surface5;
                "$pressed" = "$hue.interactive.400";
                "$hovered" = "$hue.interactive.200";
                "$focused" = "$hue.interactive.200";
                "$selected" = "$hue.interactive.200";
                "$disabled" = "$text.muted";
              };
              feedback = {
                error.base = v.red;
                warning.base = v.yellow;
                success.base = "$hue.green.400";
                info.base = v.blue;
              };
            };
            background = {
              base = v.bg;
              raised = {
                base = v.surface0;
                high = v.surface1;
                max = v.surface5;
              };
              action = {
                primary = {
                  base = "transparent";
                  "$hovered" = "$background.raised.base";
                  "$focused" = "$hue.interactive.700";
                  "$selected" = "transparent";
                };
                secondary.base = "transparent";
                destructive.base = v.red;
              };
              formfield.base = "$background.base";
              feedback = {
                error.base = "$background.base";
                warning.base = "$background.base";
                success.base = "$background.base";
                info.base = "$background.base";
              };
            };
            border.base = v.surface3;
            scrollbar.base = v.surface4;
            diff = {
              text = {
                added = v.green;
                removed = v.red;
                context = v.surface5;
                hunkHeader = v.surface5;
              };
              background = {
                added = v.diff_green_bg;
                removed = v.diff_red_bg;
                context = v.surface1;
              };
              highlight = {
                added = v.green;
                removed = v.red;
              };
              lineNumber = {
                text = v.surface5;
                background = {
                  added = v.diff_green_bg;
                  removed = v.diff_red_bg;
                };
              };
            };
            markdown = {
              text = v.fg;
              heading = v.magenta;
              link = v.blue;
              linkText = v.cyan;
              code = v.green;
              blockQuote = v.yellow;
              emphasis = v.yellow;
              strong = v.yellow;
              horizontalRule = v.surface5;
              listItem = v.blue;
              listEnumeration = v.cyan;
              image = v.blue;
              imageText = v.cyan;
              codeBlock = v.fg;
            };
            syntax = {
              comment = v.surface3;
              keyword = v.magenta;
              function = v.blue;
              variable = v.red;
              string = v.green;
              number = v.yellow;
              type = v.yellow;
              operator = v.cyan;
              punctuation = v.fg;
            };
            "@dialog" = {
              background = {
                base = "$background.raised.base";
                action.primary."$hovered" = "$background.raised.high";
              };
            };
          };
        };

      themeEntries = lib.mapAttrs' (
        name: v:
        let
          fileName = "${underscore name}.json";
        in
        lib.nameValuePair "opencode/themes/${fileName}" (
          pkgs.writeText "opencode-theme-${fileName}" (builtins.toJSON (mkTheme v))
        )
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
