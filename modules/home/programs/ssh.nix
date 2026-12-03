{ pkgs, ... }:
{
  programs.ssh = {
    enable = true;
    package = pkgs.openssh;
    enableDefaultConfig = false;
    includes = [ "~/.ssh/config.local" ];
    settings = {
      "github.com" = {
        User = "git";
        HostName = "ssh.github.com";
        Port = 443;
        IdentityFile = "~/.ssh/github";
        AddKeysToAgent = "yes";
      };
      "*" = {
        # Put the hybrid post-quantum key exchanges first and keep the classical
        # list after them. macOS's /etc/ssh/crypto.conf prepends
        # ecdh-sha2-nistp256, so without this every connection (GitHub too)
        # negotiates classical P-256. ~/.ssh/config is read before /etc, so it wins.
        KexAlgorithms = "^mlkem768x25519-sha256,sntrup761x25519-sha512";
        ServerAliveInterval = "60";
        ServerAliveCountMax = "2";
      }
      // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        IgnoreUnknown = "UseKeychain";
        AddKeysToAgent = "yes";
        UseKeychain = "yes";
      };
    };
  };
}
