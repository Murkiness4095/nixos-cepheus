{ denial, lib }:
let
  normal = denial.config;
  candidate = (denial.extendModules {
    modules = [
      {
        cepheus.fingerprint.enable = true;
        cepheus.rootfs.tmpfsRoot.enable = true;
        users.users.cepheus.initialPassword = lib.mkForce null;
        services.openssh = {
          authorizedKeysFiles = lib.mkForce [ "/persist/cepheus-fingerprint-test/authorized_keys" ];
          settings.PasswordAuthentication = false;
          settings.KbdInteractiveAuthentication = false;
        };
        boot.initrd.systemd.services.cepheus-initrd-journal.wantedBy = lib.mkForce [ ];
      }
    ];
  }).config;
in
  assert !normal.cepheus.fingerprint.enable;
  assert !normal.services.fprintd.enable;
  assert !(normal.systemd.sockets ? qseecom-gatekeeper);
  assert !(normal.fileSystems ? "/run/persist");
  assert normal.fileSystems."/".fsType == "ext4";
  assert candidate.services.fprintd.enable && !candidate.services.fprintd.enablePam;
  assert candidate.fileSystems."/".fsType == "tmpfs";
  assert candidate.fileSystems."/run/persist".options == [ "noauto" "ro" "noload" ];
  assert candidate.systemd.sockets.qseecom-gatekeeper.wantedBy == [ "sockets.target" ];
  assert builtins.elem "gatekeeper" candidate.users.users.cepheus.extraGroups;
  assert candidate.users.users.cepheus.initialPassword == null;
  assert candidate.services.openssh.authorizedKeysFiles == [ "/persist/cepheus-fingerprint-test/authorized_keys" ];
  assert candidate.services.openssh.settings.PasswordAuthentication == false;
  assert candidate.services.openssh.settings.KbdInteractiveAuthentication == false;
  assert candidate.boot.initrd.systemd.services.cepheus-initrd-journal.wantedBy == [ ];
  true
