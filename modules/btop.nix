{ ... }:
{
  flake.modules.home.btop =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      ...
    }:
    let
      btopConf = pkgs.writeText "btop.conf" ''
        #? Config file for btop

        color_theme = "current"
        theme_background = true
        truecolor = true
        force_tty = false
        vim_keys = true
        disable_mouse = true
        rounded_corners = false
        shown_boxes = "cpu proc"
        save_config_on_exit = false

        disable_presets = "Off"
        presets = "cpu:1:default,proc:0:default cpu:0:default,mem:0:default,net:0:default cpu:0:block,net:0:tty"
        terminal_sync = true
        graph_symbol = "braille"
        graph_symbol_cpu = "default"
        graph_symbol_gpu = "default"
        graph_symbol_mem = "default"
        graph_symbol_net = "default"
        graph_symbol_proc = "default"
        update_ms = 2000
        proc_sorting = "cpu lazy"
        proc_reversed = false
        proc_tree = false
        proc_colors = true
        proc_gradient = true
        proc_per_core = false
        proc_mem_bytes = true
        proc_cpu_graphs = true
        proc_info_smaps = false
        proc_left = false
        proc_filter_kernel = false
        proc_follow_detailed = true
        proc_aggregate = false
        keep_dead_proc_usage = false
        cpu_graph_upper = "Auto"
        cpu_graph_lower = "Auto"
        show_gpu_info = "Auto"
        cpu_invert_lower = true
        cpu_single_graph = false
        cpu_bottom = false
        show_uptime = true
        show_cpu_watts = true
        check_temp = true
        cpu_sensor = "Auto"
        show_coretemp = true
        cpu_core_map = ""
        temp_scale = "celsius"
        base_10_sizes = false
        show_cpu_freq = true
        freq_mode = "first"
        clock_format = "%X"
        background_update = true
        custom_cpu_name = ""
        disks_filter = ""
        mem_graphs = true
        mem_below_net = false
        zfs_arc_cached = true
        show_swap = true
        swap_disk = true
        show_disks = true
        only_physical = true
        use_fstab = true
        zfs_hide_datasets = false
        disk_free_priv = false
        show_io_stat = true
        io_mode = false
        io_graph_combined = false
        io_graph_speeds = ""
        swap_upload_download = false
        net_download = 100
        net_upload = 100
        net_auto = true
        net_sync = true
        net_iface = ""
        base_10_bitrate = "Auto"
        show_battery = true
        selected_battery = "Auto"
        show_battery_watts = true
        log_level = "WARNING"
        nvml_measure_pcie_speeds = true
        rsmi_measure_pcie_speeds = true
        gpu_mirror_graph = true
        shown_gpus = "nvidia amd intel apple"
        custom_gpu_name0 = ""
        custom_gpu_name1 = ""
        custom_gpu_name2 = ""
        custom_gpu_name3 = ""
        custom_gpu_name4 = ""
        custom_gpu_name5 = ""
      '';

      btopTheme =
        pkgs.runCommand "btop-current.theme"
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
            surface4="$(jq -er '.surface4' <<< "$surfaces")"
            is_light="$(nu --no-config-file ${paletteScript} is-light ${lib.escapeShellArg palette.bg})"

            if [[ "$is_light" == "true" ]]; then
              followed_fg=${lib.escapeShellArg palette.bg}
            else
              followed_fg=${lib.escapeShellArg palette.cyan}
            fi

            cat > "$out" <<EOF
            # Main background and text. Tmux uses colour0 as its background.
            theme[main_bg]="${palette.bg}"
            theme[main_fg]="${palette.fg}"
            theme[title]="${palette.fg}"

            # Selection, shortcuts, and inactive text
            theme[hi_fg]="${palette.cyan}"
            theme[selected_bg]="${palette.selection}"
            theme[selected_fg]="${palette.fg}"
            theme[inactive_fg]="$surface4"
            theme[proc_misc]="${palette.cyan}"

            # Box borders and dividers
            theme[cpu_box]="${palette.blue}"
            theme[mem_box]="${palette.blue}"
            theme[net_box]="${palette.blue}"
            theme[proc_box]="${palette.blue}"
            theme[div_line]="$surface4"

            # Temperature and CPU graphs
            theme[temp_start]="${palette.green}"
            theme[temp_mid]="${palette.yellow}"
            theme[temp_end]="${palette.red}"
            theme[cpu_start]="${palette.green}"
            theme[cpu_mid]="${palette.yellow}"
            theme[cpu_end]="${palette.red}"

            # Memory and disk meters
            theme[free_start]="${palette.green}"
            theme[free_mid]="${palette.cyan}"
            theme[free_end]="${palette.blue}"
            theme[cached_start]="${palette.blue}"
            theme[cached_mid]="${palette.cyan}"
            theme[cached_end]="${palette.magenta}"
            theme[available_start]="${palette.cyan}"
            theme[available_mid]="${palette.blue}"
            theme[available_end]="${palette.magenta}"
            theme[used_start]="${palette.yellow}"
            theme[used_mid]="${palette.red}"
            theme[used_end]="${palette.red}"

            # Network graphs
            theme[download_start]="${palette.cyan}"
            theme[download_mid]="${palette.blue}"
            theme[download_end]="${palette.magenta}"
            theme[upload_start]="${palette.green}"
            theme[upload_mid]="${palette.yellow}"
            theme[upload_end]="${palette.red}"

            # Process following and paused-list states
            theme[proc_pause_bg]="${palette.yellow}"
            theme[proc_follow_bg]="${palette.blue}"
            theme[proc_banner_bg]="${palette.magenta}"
            theme[proc_banner_fg]="${palette.bg}"
            theme[followed_bg]="$surface4"
            theme[followed_fg]="$followed_fg"
            EOF
          '';
    in
    {
      xdgConfig = {
        "btop/btop.conf" = btopConf;
        "btop/themes/current.theme" = btopTheme;
      };
    };
}
