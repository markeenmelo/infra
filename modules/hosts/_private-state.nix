name: {
  directory = "/var/lib/private/${name}";
  user = ":root";
  group = ":root";
  mode = ":0755";
  configureParent = true;
  parent.mode = "0700";
}
