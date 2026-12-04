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
        keys.prefix = "ctrl+a";
      };
    };
  };
}
