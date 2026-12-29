{ pkgs, inputs, ... }:
let
  master = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  awsProfile = "tl";
  awsRegion = "us-west-2";
  aws = "${pkgs.awscli2}/bin/aws --profile ${awsProfile} --region ${awsRegion}";

  # Resolve a running dev box by its owner-email tag (the SSO session name) and its
  # devbox-tier tag, since a rebuild changes its instance ID.
  # Tailscale is faster than SSM, so take it when the box answers there.
  # Usage: tl-devbox-proxy <port> <regular|admin> <tailscale name>
  devboxProxy = pkgs.writeShellScript "tl-devbox-proxy" ''
    set -euo pipefail
    export PATH="${pkgs.ssm-session-manager-plugin}/bin:$PATH"
    port="$1"
    tier="$2"
    if /usr/bin/nc -z -G 3 "$3" "$port" 2>/dev/null; then
      # Not nc: without nodelay, each key waits about 160 ms longer.
      exec ${pkgs.socat}/bin/socat - "TCP:$3:$port,nodelay"
    fi

    # Refuse a login that resolved to another account than the profile names.
    expected=$(${aws} configure get sso_account_id)
    read -r account arn < <(${aws} sts get-caller-identity --query '[Account,Arn]' --output text)
    if [ "$account" != "$expected" ]; then
      echo "tl-devbox: logged in to account $account, but profile ${awsProfile} names $expected" >&2
      exit 1
    fi
    email="''${arn##*/}"

    # A box without a devbox-tier tag is the regular one.
    ids=$(${aws} ec2 describe-instances \
      --filters "Name=tag:service,Values=devbox" "Name=tag:owner-email,Values=$email" \
                "Name=instance-state-name,Values=running" \
      --query 'Reservations[].Instances[].[InstanceId, (Tags[?Key==`devbox-tier`].Value)[0]]' \
      --output text |
      awk -v tier="$tier" '{ t = ($2 == "None" ? "regular" : $2) } t == tier { print $1 }')
    case "$(printf '%s' "$ids" | grep -c .)" in
      1) ;;
      0) echo "tl-devbox: no running $tier dev box tagged owner-email=$email" >&2; exit 1 ;;
      *) echo "tl-devbox: several running $tier dev boxes for $email:" $ids >&2; exit 1 ;;
    esac
    exec ${aws} ssm start-session --target "$ids" \
      --document-name AWS-StartSSHSession --parameters "portNumber=$port"
  '';

  devboxHost = tier: hostName: {
    User = "ubuntu";
    IdentityFile = "~/.ssh/tl-devbox";
    # The key has a passphrase and lives in gpg-agent. Name the agent here so that
    # background services without SSH_AUTH_SOCK (herdr-core) can reconnect too.
    IdentityAgent = "~/.gnupg/S.gpg-agent.ssh";
    # In its own session, or closing the first window would hang up the proxy and every
    # login that shares its connection.
    ProxyCommand = "${pkgs.util-linux}/bin/setsid ${devboxProxy} %p ${tier} ${hostName}";
    ServerAliveInterval = "30";
    ServerAliveCountMax = "3";
  };

  # The boxes' names on the tailnet.
  regularName = "devbox-romain-graux";
  adminName = "devbox-romain";

  tailscaleHost = hostName: {
    HostName = hostName;
    User = "ubuntu";
    IdentityFile = "~/.ssh/tl-devbox";
    IdentityAgent = "~/.gnupg/S.gpg-agent.ssh";
  };
in
{
  imports = [
    ../../../modules/home/tl.nix
    ../../../modules/home/claude-gateway.nix
    ../../../modules/home/opencode.nix
    ../../../modules/home/baton-app.nix
    ../../../modules/home/baton-settings.nix
  ];

  dotfiles = {
    # Company-managed: per-device keys instead of the age key (see README.md).
    secrets.enable = false;
  };

  home = {
    packages = [
      master.herdr
      pkgs.mosh
      pkgs.ssm-session-manager-plugin
    ];
    sessionVariables = {
      AWS_PROFILE = awsProfile;
      # By default mosh guesses that typing pushes the rest of the line right. The right
      # prompt proves that wrong, so mosh shows no guess and every key waits for the box.
      MOSH_PREDICTION_OVERWRITE = "yes";
    };
  };

  # The Herdr terminals of each dev box. The Herdr app itself has no local echo.
  # Without remote-ip=remote, mosh opens its own SSH connection instead of sharing one.
  programs.zsh.shellAliases = {
    admin-devbox = "mosh --experimental-remote-ip=remote tl-admin-devbox-ts -- .local/bin/hc";
    devbox = "mosh --experimental-remote-ip=remote tl-devbox-ts -- .local/bin/hc";
  };

  programs.ssh.settings = {
    "tl-devbox" = devboxHost "regular" regularName;
    "tl-admin-devbox" = devboxHost "admin" adminName;

    # The same boxes over Tailscale only, for mosh: its UDP can't ride the SSM tunnel.
    "tl-devbox-ts" = tailscaleHost regularName;
    "tl-admin-devbox-ts" = tailscaleHost adminName;

    # A new connection takes about 15 round trips to Oregon, plus the AWS calls when it
    # goes through SSM. Later logins share the first one.
    "tl-*" = {
      ControlMaster = "auto";
      ControlPath = "~/.ssh/control-%C";
      ControlPersist = "8h";
    };
  };
}
