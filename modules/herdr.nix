{
  flake.modules.homeManager.base = {
    programs.herdr = {
      enable = true;
      settings = {
        onboarding = false;
        theme.name = "terminal";
        update = {
          version_check = false;
          manifest_check = false;
        };
        keys = {
          prefix = "ctrl+a";
          resize_pane_left = "prefix+shift+h";
          resize_pane_down = "prefix+shift+j";
          resize_pane_up = "prefix+shift+k";
          resize_pane_right = "prefix+shift+l";
        };
      };
    };
  };
}
