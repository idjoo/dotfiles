# Nix dotfiles

[flake.nix](flake.nix) builds two NixOS systems and two standalone Home Manager profiles for `idjo`. Each can be updated independently.

| Host | Platform | Role | Disko target |
| --- | --- | --- | --- |
| [dog](hosts/dog) | x86_64-linux | Laptop running herbstluftwm | /dev/nvme0n1 |
| [dragon](hosts/dragon) | aarch64-linux | OCI VM running K3s and Docker | /dev/sda |

[Monkey](hosts/monkey/bootstrap.sh) has a separate Termux bootstrap script.

## Everyday use

Run these commands on the target machine. The hostname selects the system, and Home Manager uses `idjo@<hostname>`.

```sh
cd ~/dotfiles
nh os switch .
nh home switch .
```

To review changes before activation, use `nh os build .` or `nh home build .`. Make new files visible to Git with `git add -N <path>` before evaluating the flake.

## First installation

1. Boot a NixOS installer for the machine's architecture. Clone the repository with `git clone https://git.idjo.cc/idjo/dotfiles` and enter the checkout.
2. Check the host's hardware configuration and compare its Disko target with `lsblk`. **Partitioning with Disko erases the selected disk.** On a fresh disk, use the [Disko installation guide](https://github.com/nix-community/disko/blob/master/docs/quickstart.md) with the chosen host's `disko.nix`. Confirm that root and EFI are mounted under `/mnt`.
3. Restore the age identity from secure storage to `/mnt/home/idjo/.config/sops/age/keys.txt`. Set the file mode to 0600 and ensure the installed user owns the directory and key before boot. Dragon needs this identity for system secrets as well as Home Manager. Recipient rules live in [.sops.yaml](.sops.yaml). Never commit the private identity.
4. Set `host=dog` or `host=dragon`, then run `nixos-install --flake ".#$host"`. Set the admin password with `nixos-enter --root /mnt -c 'passwd idjo'`. Confirm the operator's public key is in [keys.nix](keys.nix) and keep console access until SSH and sudo work.
5. Reboot, log in as `idjo`, and clone the repository into `~/dotfiles`. From that checkout run `nix build --no-link --print-out-paths ".#homeConfigurations.idjo@$(hostname).activationPackage"` and run the printed path's `activate` script. Subsequent updates can use nh.

## Package updates

Use `pkgs.<name>` from nixos-unstable by default. If a package breaks, select `pkgs.stable.<name>` from NixOS 26.11 in the affected module and record why. The stable overlay is available to both systems and both home profiles.

```sh
nix flake update nixpkgs
nix flake update nixpkgs-stable
git diff -- flake.lock
nix eval --raw .#nixosConfigurations.dragon.config.services.k3s.package.version
```

Compare the proposed K3s version with `k3s --version` on Dragon. Avoid downgrades and skipped minor releases. Check HeatWave recovery options before upgrading the cluster. Keep existing state versions when updating inputs.

## Validation

```sh
nix fmt
nix flake check --all-systems --no-build --no-update-lock-file
system=$(nix eval --impure --raw --expr builtins.currentSystem)
nix build --no-link ".#checks.$system.formatting"
```

[Woodpecker](.woodpecker/checks.yaml) evaluates the system and home derivations on both architectures and runs the formatting check on its runner. [Treefmt](treefmt.nix) runs nixfmt, deadnix, statix and ShellCheck. Review the diff after automatic fixes. Run `nix flake check` on each native architecture to build its checks.

## Operations and recovery

- SSH accepts user keys. Root SSH is disabled. Use `idjo` and sudo. Only root needs Nix daemon trust. Keep a console open and verify a second login and `sudo -v` when changing remote access.
- On Dragon the infra repository owns OCI network rules and Tailscale policy. See `clouds/oci` and `tailscale/policy.hujson` there. The host firewall stays disabled. Dragon retains five system generations and prunes profiles daily.
- To roll back NixOS, select an earlier boot entry or run `sudo nixos-rebuild switch --rollback`. To roll back Home Manager, run `home-manager generations` and execute the selected generation's `activate` script. Reconcile the checkout before switching again.
- If secrets fail, check the age key location, permissions and recipients before restarting affected services. System rollback cannot restore application data. Dragon has no scheduled media backup in this repository.

## Extending the configuration

Add a host and architecture to `hosts` in [flake.nix](flake.nix) and create its `hosts/<name>/config.nix` and `home.nix`. Import its disk and hardware definitions from the system configuration. The flake derives system, home and check outputs from the host list.

Shared [Nix settings](modules/nixos/nix/default.nix) allow per-host garbage collection overrides. [Theme values](modules/shared/theme.nix) feed both Stylix modules. Local packages live in [pkgs](pkgs) and overrides in [overlays](overlays).

## Creating a New Module

1. Create module file (`modules/home-manager/mymodule/default.nix`):
   ```nix
   { lib, config, pkgs, ... }:
   let
     cfg = config.modules.mymodule;
   in
   {
     options.modules.mymodule = {
       enable = lib.mkEnableOption "mymodule";
       # Additional options here
     };

     config = lib.mkIf cfg.enable {
       # Configuration when enabled
       home.packages = [ pkgs.mypackage ];
     };
   }
   ```

2. Add to module index (`modules/home-manager/default.nix`):
   ```nix
   imports = [
     # ... existing imports
     ./mymodule
   ];
   ```

3. Enable in host config:
   ```nix
   modules.mymodule.enable = true;
   ```

Licensed under the [MIT License](LICENSE).
