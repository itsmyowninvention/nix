{
  inputs,
  self,
  config,
  lib,
  ...
}: {
  imports = [
    inputs.sops-nix.nixosModules.sops
  ];

  # Only configure SSH key paths if the key exists (not in CI)
  sops.age.sshKeyPaths = ["/root/.ssh/id_ed25519"];
  sops.secrets = {
    # Exa search engine API key
    exa_api_key = {
      sopsFile = "${self}/secrets/api_keys.yaml";
      owner = "zhaochanglong";
      mode = "0400";
    };
    sudocode_api_key = {
      sopsFile = "${self}/secrets/api_keys.yaml";
      owner = "zhaochanglong";
      mode = "0400";
    };
    cloudflared_tunnel_token = {
      sopsFile = "${self}/secrets/cloudflared.yaml";
      owner = "zhaochanglong";
      mode = "0400";
    };
  };

  environment.extraInit = ''
    export EXA_API_KEY="$(cat ${config.sops.secrets.exa_api_key.path})"
    export SUDOCODE_API_KEY="$(cat ${config.sops.secrets.sudocode_api_key.path})"
  '';
}
