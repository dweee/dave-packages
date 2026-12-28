{
  lib,
  mkGithubComponent,
}:
mkGithubComponent {
  owner = "Vituhlos";
  repo = "ha-ikea-bilresa";
  domain = "ikea_bilresa";
  version = "0.6.1";
  hash = "sha256-NEZrbT4AJQnp3QD/nYor0YA+hE8CdIUu+VKxXExTbzQ=";

  meta = with lib; {
    homepage = "https://github.com/Vituhlos/ha-ikea-bilresa";
    description = "Real-time MultiPressOngoing scrolling and low-latency press bindings for IKEA BILRESA Matter remotes";
    license = licenses.mit;
  };
}
