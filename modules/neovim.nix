{ inputs, ... }:
{
  flake.modules.homeManager.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      c = config.lib.stylix.colors.withHashtag;
    in
    {
      imports = [ inputs.nvf.homeManagerModules.default ];
      programs.nvf = {
        enable = true;
        defaultEditor = true;
        settings.mnw.appName = "nvim";
        settings.vim = {
          viAlias = true;
          vimAlias = true;
          options = {
            scrolloff = 8;
            signcolumn = "yes";
            undofile = true;
            ignorecase = true;
            smartcase = true;
            shiftwidth = 2;
            tabstop = 2;
          };
          lsp = {
            enable = true;
            formatOnSave = true;
          };
          formatter.conform-nvim.setupOpts = {
            format_on_save = lib.generators.mkLuaInline ''
              function()
                if not vim.g.formatsave or vim.b.disableFormatSave then
                  return
                end
                return { lsp_format = 'never', timeout_ms = 500 }
              end
            '';
            format_after_save = null;
            formatters = {
              nixfmt.args = lib.mkForce [ ];
              stylua.args = lib.mkForce [
                "--stdin-filepath"
                "$FILENAME"
                "-"
              ];
            };
          };
          languages = {
            enableTreesitter = true;
            enableExtraDiagnostics = true;
            nix = {
              enable = true;
              lsp.servers = [ "nixd" ];
              format = {
                enable = true;
                type = [ "nixfmt" ];
              };
            };
            terraform = {
              enable = true;
              lsp.servers = [ "tofu-ls" ];
              format.enable = true;
            };
            lua = {
              enable = true;
              format.enable = true;
            };
            toml = {
              enable = true;
              format.enable = true;
            };
            bash.enable = true;
            python.enable = true;
            markdown.enable = true;
            yaml.enable = true;
            json.enable = true;
            just.enable = true;
          };
          autocomplete.nvim-cmp.enable = true;
          autopairs.nvim-autopairs.enable = true;
          telescope.enable = true;
          git.gitsigns.enable = true;
          binds.whichKey.enable = true;
          statusline.lualine.enable = true;
          visuals.nvim-web-devicons.enable = true;
          extraPlugins = {
            base16-nvim.package = pkgs.vimPlugins.base16-nvim;
            everforest = {
              package = pkgs.vimPlugins.everforest;
              setup = ''
                local noctalia, palette = pcall(require, 'matugen')
                if noctalia then
                  palette.setup()
                else
                  vim.g.everforest_background = 'medium'
                  vim.g.everforest_colors_override = {
                    bg0 = { '${c.base00}', '235' },
                    bg1 = { '${c.base01}', '236' },
                    bg3 = { '${c.base02}', '238' },
                  }
                  vim.cmd.colorscheme('everforest')
                end
              '';
            };
          };
        };
      };
    };

  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    {
      programs.noctalia.settings.theme.templates.user.neovim = {
        input_path = pkgs.runCommand "neovim-noctalia.lua" {
          nativeBuildInputs = [ pkgs.luajit ];
          template = pkgs.writeText "neovim-noctalia-template.lua" ''
            local M = {}
            function M.setup()
              require('base16-colorscheme').setup({
            ${
              lib.concatStrings (
                lib.mapAttrsToList (slot: role: "    ${slot} = '{{colors.${role}.default.hex}}',\n") {
                  base00 = "surface";
                  base01 = "surface_container";
                  base02 = "surface_container_high";
                  base03 = "outline";
                  base04 = "on_surface_variant";
                  base05 = "on_surface";
                  base06 = "on_surface";
                  base07 = "on_background";
                  base08 = "error";
                  base09 = "tertiary";
                  base0A = "secondary";
                  base0B = "primary";
                  base0C = "tertiary_fixed_dim";
                  base0D = "primary_fixed_dim";
                  base0E = "secondary_fixed_dim";
                  base0F = "secondary_fixed";
                }
              )
            }  })
            end
            if _G.noctalia_signal then
              _G.noctalia_signal:close()
            end
            _G.noctalia_signal = vim.uv.new_signal()
            _G.noctalia_signal:start('sigusr1', vim.schedule_wrap(function()
              package.loaded.matugen = nil
              require('matugen').setup()
            end))
            return M
          '';
        } ''luajit -e "assert(loadfile('$template'))" && cp "$template" "$out"'';
        output_path = "$XDG_CONFIG_HOME/nvim/lua/matugen.lua";
        post_hook = "${lib.getExe' pkgs.procps "pkill"} -USR1 -x .nvim-wrapped || true";
      };
    };
}
