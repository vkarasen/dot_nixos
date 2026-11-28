{...}: {
  plugins = {
    telescope = {
      enable = true;
      # All picker keymaps invoke `:Telescope ...` commands, so a cmd trigger is
      # sufficient and moves setup + extension loading out of startup.
      lazyLoad.settings.cmd = "Telescope";
      # This telescope revision does not merge `pickers.<name>` config into
      # builtins invoked via `:Telescope`, so scalar picker options are passed
      # as `:Telescope` flags instead (pickers.<name> is dead config here).
      keymaps = {
        "<leader>ff" = "find_files hidden=true";
        "<leader>fg" = "live_grep";
        "<leader>fb" = "buffers sort_lastused=true sort_mru=true initial_mode=normal";
        "<leader>fh" = "help_tags";
        "<leader>fo" = "oldfiles initial_mode=normal";
        "<leader>fs" = "lsp_document_symbols";
      };
      settings = {
        defaults = {
          path_display = ["truncate"];
          vimgrep_arguments = [
            "rg"
            "--color=never"
            "--no-heading"
            "--with-filename"
            "--line-number"
            "--column"
            "--smart-case"
            "--hidden"
          ];
          mappings = {
            n = {
              # Guarded: delete_buffer throws on entries without a bufnr (file/
              # grep/help pickers), so only act on buffer entries. This is
              # effectively the buffers-picker binding; per-picker mappings are
              # dead in this telescope revision.
              "dd".__raw = ''
                function(prompt_bufnr)
                  local selected = require("telescope.actions.state").get_selected_entry()
                  if selected and selected.bufnr then
                    require("telescope.actions").delete_buffer(prompt_bufnr)
                  end
                end
              '';
            };
          };
        };
      };
      extensions = {
        fzf-native.enable = true;
        live-grep-args.enable = true;
      };
    };
  };
}
