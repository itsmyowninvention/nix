{
  config,
  lib,
  osConfig,
  ...
}: let
  dataDir = "${config.home.homeDirectory}/.config/sillytavern";
  secrets = osConfig.sops.secrets;
in {
  services.podman.containers = {
    sillytavern = {
      image = "ghcr.io/sillytavern/sillytavern:latest";
      environment = {
        SILLYTAVERN_LISTENADDRESS_IPV4 = "127.0.0.1";
        SILLYTAVERN_PROTOCOL_IPV6 = false;
        SILLYTAVERN_PORT = 8000;
        SILLYTAVERN_WHITELISTMODE = true;
        SILLYTAVERN_WHITELIST = ''[ "127.0.0.1" ]'';
        SILLYTAVERN_WHITELISTDOCKERHOSTS = false;
        SILLYTAVERN_ENABLEFORWARDEDWHITELIST = false;
      };
      volumes = [
        "${dataDir}/config:/home/node/app/config"
        "${dataDir}/data:/home/node/app/data"
        "${dataDir}/plugins:/home/node/app/plugins"
        "${dataDir}/extensions:/home/node/app/public/scripts/extensions/third-party"
      ];
      extraConfig.Service.ExecStartPre = [
        "/run/current-system/sw/bin/mkdir -p ${dataDir}/config ${dataDir}/data ${dataDir}/plugins ${dataDir}/extensions"
      ];
    };

    cloudflared = {
      image = "docker.io/cloudflare/cloudflared:latest";
      network = "container:sillytavern";
      user = "0:0";
      dropCapabilities = ["ALL"];
      volumes = ["${secrets.cloudflared_tunnel_token.path}:/etc/cloudflared/token:ro"];
      exec = "tunnel --no-autoupdate run --token-file /etc/cloudflared/token";
      extraConfig.Unit = {
        Requires = "podman-sillytavern.service";
        After = "podman-sillytavern.service";
        PartOf = "podman-sillytavern.service";
      };
    };
  };
}
