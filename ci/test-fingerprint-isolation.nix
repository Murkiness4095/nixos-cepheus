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
  });
  readOnly = candidate.config;
  enrollment = (candidate.extendModules {
    modules = [ { cepheus.fingerprint.allowAuthenticatedRpmbWrites = true; } ];
  }).config;
in
  assert !(readOnly.systemd.services ? qseecom-secure-storage);
  assert enrollment.fileSystems."/run/persist".options == [ "noauto" "ro" "noload" ];
  assert enrollment.systemd.services.qseecom-secure-storage.overrideStrategy == "asDropin";
  assert lib.hasSuffix " --authenticated-rpmb-with-readonly-persist" (
    lib.last enrollment.systemd.services.qseecom-secure-storage.serviceConfig.ExecStart
  );
  assert !normal.cepheus.fingerprint.enable;
  assert !normal.services.fprintd.enable;
  assert !(normal.systemd.sockets ? qseecom-gatekeeper);
  assert !(normal.fileSystems ? "/run/persist");
  assert normal.fileSystems."/".fsType == "ext4";
  assert readOnly.services.fprintd.enable && !readOnly.services.fprintd.enablePam;
  assert readOnly.fileSystems."/".fsType == "tmpfs";
  assert readOnly.fileSystems."/run/persist".options == [ "noauto" "ro" "noload" ];
  assert readOnly.systemd.sockets.qseecom-gatekeeper.wantedBy == [ "sockets.target" ];
  assert builtins.elem "gatekeeper" readOnly.users.users.cepheus.extraGroups;
  assert readOnly.users.users.cepheus.initialPassword == null;
  assert readOnly.services.openssh.authorizedKeysFiles == [ "/persist/cepheus-fingerprint-test/authorized_keys" ];
  assert readOnly.services.openssh.settings.PasswordAuthentication == false;
  assert readOnly.services.openssh.settings.KbdInteractiveAuthentication == false;
  assert readOnly.boot.initrd.systemd.services.cepheus-initrd-journal.wantedBy == [ ];
  true
