# Public identity material: the one place that says which keys are "me".
# Work identity (email, GPG key, SSH keys) is deliberately absent: this repo is public and
# work stays unlinked. It lives in secrets/config.yaml (gitIdentity/work, gpgKeys/work).
# Private halves: GPG subkeys in secrets/config.yaml (gpgKeys/*); SSH keys are generated
# on each device and never leave it. The personal GPG master is offline (Vaultwarden note,
# passphrase-encrypted).
let
  ssh = {
    # One personal key per device, generated on the device (modules/home-manager/ssh).
    # Trusted for login on every machine and registered on Gitea, GitHub idjoo and GitLab idjo.
    personal = {
      dragon = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINSqZBcmmAwQzh9z9Qiw4GJLapUAfD7kH0Vw1vGs7EKR idjo@dragon";
      dog = null;
      monkey = null;
    };

    # The old shared key (sops sshKeys/idjo). Set to null once every device above has
    # its own key registered.
    legacy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOWyabW5NL2Ul6e1/FIn/nbx+Dl1GlpBOtNDRhba6YLd vian@idjo.cc";
  };
in
{
  inherit ssh;

  # What every machine trusts in authorized_keys.
  authorizedKeys = builtins.filter (k: k != null) (builtins.attrValues ssh.personal ++ [ ssh.legacy ]);

  gpg = {
    # vian@idjo.cc: certify-only master, 2y signing subkey. Public key: keys/personal.asc
    personal = "6ECBF8E7428E284AF4435E1911BED88FF80D2578";
    # gitea@idjo.cc: Gitea's instance signing key, certified by the personal master.
    # Public key: keys/gitea.asc
    gitea = "D30B6CF07CBF4392A96024E0C5149CD19A9E0AF4";
  };
}
