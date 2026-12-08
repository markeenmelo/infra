{ inputs, ... }:
{
  flake.modules.homeManager.base =
    { config, pkgs, ... }:
    let
      c = config.lib.stylix.colors.withHashtag;
    in
    {
      programs.neovim = {
        enable = true;
        defaultEditor = true;
        viAlias = true;
        vimAlias = true;
        plugins = [
          pkgs.vimPlugins.base16-nvim
          {
            plugin = pkgs.vimPlugins.everforest;
            type = "lua";
            config = ''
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
          }
        ];
      };
    };

  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    {
      programs.noctalia.settings.theme.templates.user.neovim = {
        input_path = "${inputs.noctalia-templates}/neovim/matugen-template.lua";
        output_path = "$XDG_CONFIG_HOME/nvim/lua/matugen.lua";
        post_hook = "${lib.getExe' pkgs.procps "pkill"} -USR1 -x nvim || true";
      };
    };
}
