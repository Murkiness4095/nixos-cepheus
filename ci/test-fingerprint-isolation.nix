{ denial, lib }:
let
  normal = denial.config;
  candidate = (denial.extendModules {
    modules = [
      {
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
  hardware = (candidate.extendModules {
    modules = [ { cepheus.fingerprint.enable = true; } ];
  }).config;
  gatekeeper = hardware.systemd.sockets.qseecom-gatekeeper;
  storage = hardware.systemd.services.qseecom-secure-storage;
  fprintd = hardware.systemd.services.fprintd;
  login = hardware.services.greetd.settings;
in
  assert login.default_session == login.initial_session;
  assert login.default_session.user == hardware.services.displayManager.autoLogin.user;
  assert !(readOnly.systemd.sockets ? qseecom-gatekeeper);
  assert !(readOnly.systemd.services ? qseecom-secure-storage);
  assert !readOnly.services.fprintd.enable;
  assert hardware.fileSystems."/run/persist".options == [ "noauto" "ro" "noload" ];
  assert lib.hasSuffix " --authenticated-rpmb-with-readonly-persist" (lib.last storage.serviceConfig.ExecStart);
  assert gatekeeper.wantedBy == [ "multi-user.target" ];
  assert gatekeeper.unitConfig.DefaultDependencies == false;
  assert builtins.elem "qseecom-secure-storage.service" gatekeeper.bindsTo;
  assert builtins.elem "qseecom-secure-storage.service" gatekeeper.after;
  assert builtins.elem "qseecom-gatekeeper.socket" fprintd.bindsTo;
  assert builtins.elem "qseecom-gatekeeper.socket" fprintd.after;
  assert hardware.services.fprintd.enable && !hardware.services.fprintd.enablePam;
  assert builtins.elem "gatekeeper" hardware.users.users.cepheus.extraGroups;
  assert !normal.cepheus.fingerprint.enable;
  assert !normal.services.fprintd.enable;
  assert !(normal.systemd.sockets ? qseecom-gatekeeper);
  assert !(normal.fileSystems ? "/run/persist");
  assert normal.fileSystems."/".fsType == "ext4";
  assert readOnly.fileSystems."/".fsType == "tmpfs";
  assert !(readOnly.fileSystems ? "/run/persist");
  assert !(builtins.elem "gatekeeper" readOnly.users.users.cepheus.extraGroups);
  assert readOnly.users.users.cepheus.initialPassword == null;
  assert readOnly.services.openssh.authorizedKeysFiles == [ "/persist/cepheus-fingerprint-test/authorized_keys" ];
  assert readOnly.services.openssh.settings.PasswordAuthentication == false;
  assert readOnly.services.openssh.settings.KbdInteractiveAuthentication == false;
  assert readOnly.boot.initrd.systemd.services.cepheus-initrd-journal.wantedBy == [ ];
  true
